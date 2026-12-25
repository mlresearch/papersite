"""Offline test: jekyll-theme citeproc.yaml and paper page preserve strings and paragraphs.

Renders ``assets/bib/citeproc.yaml`` (and, when theme layouts/includes are
present, ``_layouts/inproceedings.html``) from a local ``mlresearch/jekyll-theme``
checkout against a tiny fixture Jekyll site. Checks that:
- names such as ``No``, ``True`` or ``Null`` stay strings rather than YAML 1.1
  booleans/null, and special/control characters round-trip cleanly;
- wrapped lines fold to spaces while paragraph breaks (``\\n\\n``) survive in
  ``citeproc.yaml`` and BibTeX export;
- ``paper_abstract.html`` renders multi-paragraph abstracts as ``<p>`` blocks
  without running kramdown over inline math (``$x_1 + x_2$``), while keeping
  single-paragraph abstracts unwrapped;
- line-oriented RIS, EndNote, and Open Graph descriptions stay single-line.

The theme checkout defaults to ``../jekyll-theme`` beside ``papersite``;
override with ``JEKYLL_THEME_DIR``. The ``jekyll`` executable is taken from
``JEKYLL`` or else ``PATH``. Skipped if either is unavailable.

Run with:
    pytest tests/python/test_citeproc_template.py -v
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path
from typing import Any

import pytest
import yaml

PAPERSITE_ROOT = Path(__file__).resolve().parents[2]
THEME_DIR = Path(
    os.environ.get("JEKYLL_THEME_DIR", PAPERSITE_ROOT.parent / "jekyll-theme")
)
TEMPLATE = THEME_DIR / "assets" / "bib" / "citeproc.yaml"

AUTHORS = [
    {"given": "True", "family": "No"},
    {"given": "Yes", "family": "Null"},
    {"given": "~", "family": "On"},
    {"given": "1e3", "family": "@Off"},
    {"given": "Seán", "family": "O'Brien", "suffix": "Jr."},
    {"given": "Ludwig", "prefix": "van", "family": "Beethoven"},
]
EDITORS = [{"given": "False", "family": "Y"}]
TITLE = "Yes: a study of re\x02port \"quoting\" and back\\slashes"
ABSTRACT = (
    "No.\nTrue: a wrapped\r\nabstract with $x_1 + x_2$.\n\n\n"
    "Second 'paragraph'\nwrapped too."
)
EXPECTED_ABSTRACT = (
    "No. True: a wrapped abstract with $x_1 + x_2$.\n\n"
    "Second 'paragraph' wrapped too."
)
SINGLE_PARA_ABSTRACT = "Single\nwrapped paragraph with $a_1 + a_2$."
EXPECTED_SINGLE_PARA_ABSTRACT = "Single wrapped paragraph with $a_1 + a_2$."
NOTE = "On\nhold"
EXPECTED_NOTE = "On hold"
PUBLISHER = "PMLR"
CONTAINER_TITLE = "Proceedings of No Conference"


def _write_site(site: Path, include_layouts: bool) -> None:
    """Write a minimal Jekyll site rendering citeproc.yaml (and paper HTML if available)."""
    (site / "_posts").mkdir(parents=True)
    (site / "assets" / "bib").mkdir(parents=True)
    shutil.copy(TEMPLATE, site / "assets" / "bib" / "citeproc.yaml")
    if include_layouts:
        shutil.copytree(THEME_DIR / "_includes", site / "_includes")
        shutil.copytree(THEME_DIR / "_layouts", site / "_layouts")

    config = {
        "title": "Fixture",
        "url": "https://proceedings.mlr.press",
        "baseurl": "/v0",
        "github_username": "mlresearch",
        "editor": EDITORS,
        "markdown": "kramdown",
        "permalink": "/:title.html",
        "style": "pmlr",
        "display": {
            "copy_button": {"bibtex": True, "endnote": True, "ris": True, "apa": True}
        },
        "plugins": ["jekyll-feed", "jekyll-seo-tag"],
    }
    (site / "_config.yml").write_text(yaml.safe_dump(config), encoding="utf-8")

    layout = "inproceedings" if include_layouts else None
    posts = [
        (
            "2026-12-25-no26a.md",
            {
                "title": TITLE,
                "abstract": ABSTRACT,
                "note": NOTE,
                "layout": layout,
                "series": "Proceedings of Machine Learning Research",
                "publisher": PUBLISHER,
                "container-title": CONTAINER_TITLE,
                "address": "Yes",
                "id": "no26a",
                "order": 1,
                "volume": 0,
                "page": "1-10",
                "author": AUTHORS,
                "issued": {"date-parts": [2026, 12, 25]},
            },
        ),
        (
            "2026-12-25-solo26a.md",
            {
                "title": "Single Paragraph Paper",
                "abstract": SINGLE_PARA_ABSTRACT,
                "layout": layout,
                "series": "Proceedings of Machine Learning Research",
                "publisher": PUBLISHER,
                "container-title": CONTAINER_TITLE,
                "id": "solo26a",
                "order": 2,
                "volume": 0,
                "page": "11-20",
                "author": [{"given": "Jane", "family": "Doe"}],
                "issued": {"date-parts": [2026, 12, 25]},
            },
        ),
    ]
    for filename, front_matter in posts:
        post = "---\n" + yaml.safe_dump(front_matter, allow_unicode=True) + "---\n"
        (site / "_posts" / filename).write_text(post, encoding="utf-8")


@pytest.fixture(scope="module")
def built_site() -> dict[str, Any]:
    if not TEMPLATE.is_file():
        pytest.skip(f"jekyll-theme template not found at {TEMPLATE}")
    jekyll = os.environ.get("JEKYLL") or shutil.which("jekyll")
    if jekyll is None:
        pytest.skip("jekyll executable not found (set JEKYLL or add it to PATH)")

    include_layouts = (THEME_DIR / "_includes").is_dir() and (THEME_DIR / "_layouts").is_dir()
    with tempfile.TemporaryDirectory() as tmp:
        site = Path(tmp) / "site"
        _write_site(site, include_layouts=include_layouts)
        env = {k: v for k, v in os.environ.items() if k != "BUNDLE_GEMFILE"}
        # Run from the fixture site so Jekyll does not activate papersite's Gemfile.
        result = subprocess.run(
            [jekyll, "build", "--source", str(site), "--destination", str(site / "_site")],
            capture_output=True,
            text=True,
            cwd=site,
            env=env,
        )
        assert result.returncode == 0, f"jekyll build failed:\n{result.stdout}\n{result.stderr}"
        raw_yaml = (site / "_site" / "assets" / "bib" / "citeproc.yaml").read_text(encoding="utf-8")
        pages = {}
        if include_layouts:
            pages["no26a"] = (site / "_site" / "no26a.html").read_text(encoding="utf-8")
            pages["solo26a"] = (site / "_site" / "solo26a.html").read_text(encoding="utf-8")

    papers = yaml.safe_load(raw_yaml)
    assert isinstance(papers, list) and len(papers) == 2, raw_yaml
    return {"papers": papers, "pages": pages}


def test_text_fields_round_trip(built_site: dict[str, Any]) -> None:
    paper = built_site["papers"][0]
    assert paper["title"] == TITLE
    assert paper["publisher"] == PUBLISHER
    assert paper["container-title"] == CONTAINER_TITLE
    assert paper["address"] == "Yes"


def test_wrapped_lines_fold_and_paragraphs_survive(built_site: dict[str, Any]) -> None:
    paper, solo = built_site["papers"]
    assert paper["abstract"] == EXPECTED_ABSTRACT
    assert paper["note"] == EXPECTED_NOTE
    assert solo["abstract"] == EXPECTED_SINGLE_PARA_ABSTRACT


def test_author_names_stay_strings(built_site: dict[str, Any]) -> None:
    assert built_site["papers"][0]["author"] == AUTHORS


def test_editor_names_stay_strings(built_site: dict[str, Any]) -> None:
    assert built_site["papers"][0]["editor"] == EDITORS


def test_html_abstract_paragraphs_and_math_safety(built_site: dict[str, Any]) -> None:
    if not built_site["pages"]:
        pytest.skip("Theme _includes/_layouts not present")

    html = built_site["pages"]["no26a"]
    m = re.search(r'<div id="abstract" class="abstract">(.*?)</div>', html, re.DOTALL)
    assert m, html
    inner = m.group(1)
    assert "<p>No. True: a wrapped abstract with $x_1 + x_2$.</p>" in inner
    assert "<p>Second 'paragraph' wrapped too.</p>" in inner
    assert "<em>" not in inner

    solo_html = built_site["pages"]["solo26a"]
    m_solo = re.search(r'<div id="abstract" class="abstract">(.*?)</div>', solo_html, re.DOTALL)
    assert m_solo, solo_html
    assert "<p>" not in m_solo.group(1)
    assert EXPECTED_SINGLE_PARA_ABSTRACT in m_solo.group(1)


def test_ris_endnote_and_opengraph_stay_single_line(built_site: dict[str, Any]) -> None:
    if not built_site["pages"]:
        pytest.skip("Theme _includes/_layouts not present")

    html = built_site["pages"]["no26a"]
    expected_flat = "No. True: a wrapped abstract with $x_1 + x_2$. Second 'paragraph' wrapped too."
    assert f"AB  - {expected_flat}\n" in html
    assert "N1  - On hold\n" in html
    assert f"%X {expected_flat}\n" in html
    assert "%Z On hold\n" in html

    og = re.search(r'<meta property="og:description" content="([^"]*)"', html)
    assert og and "\n" not in og.group(1)
