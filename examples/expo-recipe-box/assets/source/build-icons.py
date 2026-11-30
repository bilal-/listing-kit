#!/usr/bin/env python3
"""Rebuild the Expo artwork with Python 3 and ImageMagick 7."""
from pathlib import Path
import subprocess
import xml.etree.ElementTree as ET

SOURCE = Path(__file__).resolve().parent
ET.register_namespace("", "http://www.w3.org/2000/svg")


def render(name, size, scale=1, background=True, monochrome=False):
    svg = ET.parse(SOURCE / "recipe-box.svg").getroot()
    paper = svg.find("*[@id='paper']")
    box = svg.find("*[@id='box']")
    if scale:
        box.set("transform", "translate(50 50) scale({}) translate(-50 -50)".format(scale))
    else:
        svg.remove(box)
    if monochrome:
        # Render a luminance mask. The card outlines and spoon become cutouts.
        paper.set("fill", "black")
        positive = {"#AF5C43", "#F3E3CD", "#994529"}
        for node in box.iter():
            color = node.get("fill")
            if color:
                node.set("fill", "white" if color in positive else "black")
    elif not background:
        svg.remove(paper)

    # Supersample the same vector master even for the 48px favicon.
    svg.set("width", str(size * 3))
    svg.set("height", str(size * 3))
    args = ["magick", "-background", "none", "svg:-", "-resize", "{}x{}".format(size, size)]
    if monochrome:
        args.extend(["-alpha", "off", "-background", "white", "-alpha", "shape"])
    fmt = "PNG32" if monochrome or not background else "PNG24"
    args.extend(["-strip", "-define", "png:exclude-chunk=date,time",
                 fmt + ":" + str(SOURCE.parent / name)])
    subprocess.run(args, input=ET.tostring(svg), check=True)


if __name__ == "__main__":
    render("icon.png", 1024)
    render("favicon.png", 48)
    render("android-icon-background.png", 512, scale=0)
    render("android-icon-foreground.png", 512, scale=0.66, background=False)
    render("android-icon-monochrome.png", 432, scale=0.66, monochrome=True)
    render("splash-icon.png", 1024, scale=0.8, background=False)
