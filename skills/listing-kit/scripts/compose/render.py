#!/usr/bin/env python3
"""Render one marketing image from a bundled or checked app template. Standard library only.

This is the layer between the plan and the browser: it takes plain values (text,
colours, font files, a raw capture, a size), fills a template, renders it through
cdp.Renderer with every request served from an allow-list, and reports the checks
that need a browser (fit, contrast). It knows nothing about listing.json.
"""
from dataclasses import dataclass, field
import html
import os
import re
import sys
import pixels

import cdp
import fontcheck

HERE = os.path.dirname(os.path.abspath(__file__))
TEMPLATES = os.path.normpath(os.path.join(HERE, "..", "..", "templates"))
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import template_values

RTL = {"ar", "he", "fa", "ur", "ps", "sd", "yi", "dv"}
# Text is "large" (3:1 is enough) from this many px on a 390-px-wide phone.
LARGE_PX, LARGE_BOLD_PX, REF_WIDTH = 24.0, 19.0, 390.0
# A caption or detail line that wraps further than this is too long for the canvas.
MAX_LINES = 2


class RenderError(Exception):
    pass


def text_dir(locale):
    return "rtl" if locale.split("-")[0].lower() in RTL else "ltr"


def needed_ratio(px, bold, canvas_width):
    scaled = px * REF_WIDTH / canvas_width
    return 3.0 if scaled >= LARGE_PX or (bold and scaled >= LARGE_BOLD_PX) else 4.5


@dataclass(frozen=True)
class Asset:
    path: str
    data: bytes = field(repr=False)

    def __fspath__(self):
        return self.path


def asset_data(asset):
    return asset.data if isinstance(asset, Asset) else asset


def _fonts_css(fonts):
    """fonts: {"headline": [paths], "detail": [paths]} -> (css, assets). Each role is one
    family built from the files in order, so a later file supplies missing characters."""
    css, assets = [], {}
    for role, family in (("headline", "LK Headline"), ("detail", "LK Detail")):
        paths = fonts.get(role) or []
        if not paths:
            raise RenderError("no font given for %s" % role)
        for i, path in enumerate(paths):
            ext = os.path.splitext(path)[1].lower()
            if ext not in (".ttf", ".otf"):
                raise RenderError("font must be .ttf or .otf: %s" % path)
            url = "/fonts/%s-%d%s" % (role, i, ext)
            assets[url] = asset_data(path)
            # One family per file, listed in order in font-family below.
            css.append('@font-face{font-family:"%s %d";src:url(%s)}' % (family, i, url))
        stack = ",".join('"%s %d"' % (family, i) for i in range(len(paths)))
        css.append(':root{--font-%s:%s}' % (role, stack))
    return "\n".join(css), assets


def _vars(style, shot=None):
    pal = style.get("palette") or {}
    bg = pal.get("background")
    bezel = style.get("bezel") or {}
    if not isinstance(bg, list) or not bg:
        raise RenderError("palette.background must be a non-empty colour list")
    for c in bg + [pal.get("ink"), pal.get("detail", pal.get("ink")),
                   bezel.get("color", pal.get("ink")), bezel.get("shadow", "#00000040")]:
        if not template_values.colour(c):
            raise RenderError("colour must be #RRGGBB or #RRGGBBAA: %r" % c)
    for key, limit in (("width", 10), ("radius", 50)):
        if key in bezel and not template_values.measurement(bezel[key], limit):
            raise RenderError("bezel.%s must be a number in [0,%d]" % (key, limit))
    if shot and (len(shot) != 2 or any(type(n) is not int or not 0 < n <= 100000 for n in shot)):
        raise RenderError("invalid capture dimensions")
    v = {"--bg-a": bg[0], "--bg-b": bg[-1], "--ink": pal["ink"], "--detail": pal.get("detail", pal["ink"]),
         "--bezel": bezel.get("color", pal["ink"]), "--bezel-w": str(bezel.get("width", 1.2)),
         "--radius": str(bezel.get("radius", 5)), "--shadow": bezel.get("shadow", "#00000040")}
    if "gap" in style:
        if not template_values.measurement(style["gap"], 100):
            raise RenderError("graphic gap must be a number in [0,100]")
        v["--graphic-gap"] = f"{style['gap']}vmin"
    if "align" in style:
        if style["align"] not in ("start", "center"):
            raise RenderError("graphic alignment must be start or center")
        v["--graphic-align"] = style["align"]
    if shot:
        v["--shot-w"], v["--shot-h"] = str(shot[0]), str(shot[1])
    return ":root{%s}" % ";".join("%s:%s" % kv for kv in sorted(v.items()))


PROBE = r"""(userLayout => {
  const out = {overflow: [], text: [], device: null};
  const W = innerWidth, H = innerHeight;
  const pixel = document.createElement("canvas");
  pixel.width = pixel.height = 1;
  const ctx = pixel.getContext("2d", {willReadFrequently: true, colorSpace: "srgb"});
  function srgb(color) {
    // Paint the opaque colour in sRGB so premultiplication cannot round away
    // low-alpha channels. Chromium serializes alpha after a slash or rgba comma.
    let alpha = 1;
    const separator = color.startsWith("rgba(") ? color.lastIndexOf(",") : color.lastIndexOf("/");
    if (separator >= 0) {
      const value = color.slice(separator + 1, -1).trim();
      alpha = value === "none" ? 0 : parseFloat(value) / (value.endsWith("%") ? 100 : 1);
      color = color.slice(0, separator) + ")";
    }
    ctx.fillStyle = color;
    ctx.fillRect(0, 0, 1, 1);
    return [...ctx.getImageData(0, 0, 1, 1).data.slice(0, 3), alpha];
  }
  for (const el of document.querySelectorAll('[data-check="text"]')) {
    const r = el.getBoundingClientRect(), cs = getComputedStyle(el);
    let clipped = 0;
    if (userLayout && el.textContent.trim()) {
      if (cs.overflowY !== "visible") clipped = el.scrollHeight - el.clientHeight;
      for (let node=el.parentElement; node; node=node.parentElement) {
        const box = node.getBoundingClientRect(), css = getComputedStyle(node);
        if (css.overflowX !== "visible") clipped = Math.max(clipped, box.left-r.left, r.right-box.right);
        if (css.overflowY !== "visible") clipped = Math.max(clipped, box.top-r.top, r.bottom-box.bottom);
      }
    }
    const over = Math.max(clipped, el.scrollWidth - Math.ceil(r.width), -r.left, r.right - W, r.bottom - H, -r.top, 0);
    if (over > 1) out.overflow.push({text: el.textContent.slice(0, 60), by: Math.round(over)});
    const lh = parseFloat(cs.lineHeight) || parseFloat(cs.fontSize) * 1.2;
    const rgba = srgb(cs.color);
    let opacity = rgba.pop();
    for (let node=el; node; node=node.parentElement) opacity *= Number(getComputedStyle(node).opacity);
    rgba.push(opacity);
    out.text.push({family:cs.fontFamily, value:el.innerText, rect:[r.left,r.top,r.right,r.bottom], rgba, px: parseFloat(cs.fontSize), bold: parseInt(cs.fontWeight) >= 600, colour: cs.color,
                   lines: Math.round(r.height / lh), sample: el.textContent.slice(0, 60),
                   top: r.top / H, bottom: r.bottom / H, area: (r.width * r.height) / (W * H), empty: !el.textContent.trim()});
  }
  const d = document.querySelector('[data-check="device"]');
  if (d) {
    const img = d.matches("img") ? d : d.querySelector("img");
    if (!img) {
      out.deviceProblem = "data-check=device requires an img";
      return out;
    }
    const r = img.getBoundingClientRect(), fit = getComputedStyle(img).objectFit;
    const sw = r.width / img.naturalWidth, sh = r.height / img.naturalHeight;
    const scales = {contain: Math.min(sw,sh), cover: Math.max(sw,sh),
                    "scale-down": Math.min(1,sw,sh), none: 1};
    const w = fit === "fill" ? r.width : img.naturalWidth*scales[fit];
    const h = fit === "fill" ? r.height : img.naturalHeight*scales[fit];
    const x = r.left+(r.width-w)/2, y = r.top+(r.height-h)/2;
    let l=Math.max(0,r.left,x), t=Math.max(0,r.top,y);
    let right=Math.min(W,r.right,x+w), bottom=Math.min(H,r.bottom,y+h);
    for (let node=img.parentElement; node; node=node.parentElement) {
      if (getComputedStyle(node).overflow === "visible") continue;
      const box=node.getBoundingClientRect();
      l=Math.max(l,box.left); t=Math.max(t,box.top);
      right=Math.min(right,box.right); bottom=Math.min(bottom,box.bottom);
    }
    const visible=Math.max(0,right-l)*Math.max(0,bottom-t);
    out.device={objectFit:fit, crop:w*h ? Math.max(0,1-visible/(w*h)) : 1,
                cutTop:Math.max(0,t-y)/h, cutBottom:Math.max(0,y+h-bottom)/h};
  }
  return out; })"""


def _fill(template, values, user=None):
    if user is None:
        template_values.template_name(template)
        with open(os.path.join(TEMPLATES, template + ".html"), encoding="utf-8") as f:
            page = f.read()
    else:
        return user.fill(values)

    def sub(m):
        key = m.group(1)
        if key not in values:
            raise RenderError("template %s needs a value for %s" % (template, key))
        return values[key]
    return re.sub(r"\{\{(\w+)\}\}", sub, page)


def _brand(logo, icon, name, assets):
    if logo or icon:
        path = logo or icon
        ext = os.path.splitext(path)[1].lower()
        if ext not in (".png", ".svg", ".jpg", ".jpeg", ".webp"):
            raise RenderError("unsupported brand image: %s" % path)
        role = "logo" if logo else "icon"
        url = "/" + role + ext
        assets[url] = asset_data(path)
        image = '<img class="%s" src="%s" alt="">' % (role, url)
        if logo:
            return image
    else:
        image = ""
    return image + '<span class="name" data-check="text">%s</span>' % html.escape(name or "")


def page_assets(template, locale, style, fonts, text, raw=None, shot_size=None,
                logo=None, icon=None, app_name=None, fit="contain", user=None):
    fonts_css, assets = _fonts_css(fonts)
    esc = lambda s: html.escape(s or "")  # noqa: E731
    values = {"lang": html.escape(locale), "dir": text_dir(locale), "fit": fit if fit in ("contain", "bleed", "cover") else "contain",
              "caption": esc(text.get("caption")), "detail": esc(text.get("detail")), "headline": esc(text.get("headline")),
              "rows": "".join('<div><dt data-check="text">%s</dt><dd data-check="text">%s</dd></div>'  % (esc(a), esc(b)) for a, b in text.get("rows", [])),
              "brand": _brand(logo, icon, app_name, assets) if user or template in ("panel", "feature", "header") else ""}
    if user:
        assets.update(user.assets)
    page = _fill(template, values, user)
    if not user and template in ("feature", "header"):
        container = "body" if template == "feature" else ".header"
        rules = []
        if "align" in style:
            rules.extend([container + "{align-items:var(--graphic-align)}",
                          ".headline,.detail{text-align:var(--graphic-align)}"])
        if "gap" in style:
            rules.append(container + "{gap:var(--graphic-gap)}")
        if rules:
            page = page.replace("</style>", "\n".join(rules) + "\n</style>", 1)
    assets["/index.html"] = page.encode("utf-8")
    assets["/fonts.css"] = (fonts_css + "\n" + _vars(style, shot_size)).encode("utf-8")
    assets["/base.css"] = os.path.join(TEMPLATES, "base.css")
    if raw:
        assets["/raw.png"] = raw
    return assets


def render(renderer, template, size, locale, style, fonts, text, raw=None, shot_size=None,
           logo=None, icon=None, app_name=None, fit="contain", deadline=None, user=None):
    if deadline is None:
        deadline = cdp.new_deadline()
    width, height = size
    assets = page_assets(template, locale, style, fonts, text, raw, shot_size, logo, icon, app_name, fit, user)
    problems = []
    probe = PROBE + ("(true)" if user else "(false)")
    png, info = renderer.render(assets, width, height, probe=probe, background=True, deadline=deadline)
    strings = {"headline": [], "detail": []}
    for box in info["text"]:
        family = box["family"].split(",")[0].strip(' "')
        role = {"LK Headline 0": "headline", "LK Detail 0": "detail"}.get(family)
        if not role:
            raise RenderError("undeclared font family %s for %s" % (family, box["sample"]))
        strings[role].append(box["value"])
    for role, values in strings.items():
        gone = fontcheck.missing("\n".join(values), [asset_data(font) for font in fonts[role]])
        if gone:
            problems.append("no %s font has: %s" % (role, ", ".join(fontcheck.describe(c) for c in gone)))
    refused = [u for u in renderer.refused if not u.endswith("/favicon.ico")]
    if refused:
        problems.append("template asked for something outside its allow-list: %s" % ", ".join(refused[:3]))
    for o in info["overflow"]:
        problems.append("text does not fit (%d px over): %s" % (o["by"], o["text"]))
    for t in info["text"]:
        if not t["empty"] and t["lines"] > MAX_LINES:
            problems.append("text takes %d lines (at most %d): %s" % (t["lines"], MAX_LINES, t["sample"]))
    worst = None
    ratios = pixels.contrast_boxes(info.pop("background"), size, info["text"], check_time=lambda: cdp.time_left(deadline))
    for t, have in zip(info["text"], ratios):
        if t["empty"]:
            continue
        need = needed_ratio(t["px"], t["bold"], width)
        worst = have if worst is None else min(worst, have)
        if have < need:
            problems.append("contrast %.2f:1 for %s (%s), needs %.1f:1" % (have, t["sample"], t["colour"], need))
    if info.get("deviceProblem"):
        problems.append(info["deviceProblem"])
    dev = info.get("device")
    if dev and fit == "contain" and dev["crop"] > 0.00001:
        problems.append("the capture is cropped (%.2f%%)" % (dev["crop"] * 100))
    report = {"problems": problems, "overflow": info["overflow"], "worstContrast": worst,
              "textShare": round(sum(t["area"] for t in info["text"] if not t["empty"]), 4),
              "device": dev, "bleedCut": dev["cutTop" if template == "caption-bottom" else "cutBottom"] if dev else 0}
    return png, report


def open_browser(path=None):
    b = cdp.Browser(path)
    return b, cdp.Renderer(b)
