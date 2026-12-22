"""Fills in the version and the changelog from the project."""
import os
import re

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


def read(*path):
    with open(os.path.join(ROOT, *path), encoding="utf-8") as f:
        return f.read()


def changelog():
    text = read("CHANGELOG.md")
    text = text[re.search(r"^## \[\d", text, re.M).start():]  # From the newest release on.
    return re.sub(r"^## \[([\d.]+)\]\s*[–-]\s*(\S+)", r"## \1 { #v\1 }\n\n*\2*", text, flags=re.M)


def version():
    return re.search(r"MARKETING_VERSION: ([\d.]+)", read("apple", "project.yml")).group(1)


def on_page_markdown(markdown, **_):
    if "<!-- changelog -->" in markdown:
        markdown = markdown.replace("<!-- changelog -->", changelog())
    return markdown.replace("{{ version }}", version())
