"""Fills in the version and the changelog from the project."""
import hashlib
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


def on_post_page(output, **_):
    """The link to our styles changes with their content, so browsers never use an old copy."""
    tag = hashlib.sha256(read("website", "content", "assets", "extra.css").encode()).hexdigest()[:8]
    return output.replace("assets/extra.css\"", f"assets/extra.css?v={tag}\"")
