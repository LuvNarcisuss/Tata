"""Render the dated English agreements to deterministic, phone-sized PDFs."""

from pathlib import Path

from reportlab.lib.colors import HexColor
from reportlab.lib.utils import simpleSplit
from reportlab.pdfgen.canvas import Canvas


SOURCE = Path(__file__).resolve().parent
RESOURCES = SOURCE.parents[1] / "Tata" / "Resources"
WIDTH, HEIGHT = 408, 690
MARGIN = 24


def render(name):
    source = (SOURCE / f"{name}.md").read_text(encoding="utf-8").strip()
    title_line, edition, content = source.split("\n\n", 2)
    title = title_line.removeprefix("# ")
    pages = content.split("\n\n---\n\n")
    pdf = Canvas(str(RESOURCES / f"Tata{name}.pdf"), pagesize=(WIDTH, HEIGHT), invariant=1)
    pdf.setTitle(f"Tata | {title}")
    pdf.setAuthor("Tata")
    pdf.setSubject(edition)
    for number, page in enumerate(pages, 1):
        pdf.setFillColor(HexColor("#FBF7EE"))
        pdf.rect(0, 0, WIDTH, HEIGHT, stroke=0, fill=1)
        pdf.setFillColor(HexColor("#2539AC"))
        pdf.setFont("Times-Bold", 22)
        pdf.drawString(MARGIN, HEIGHT - 39, "Tata")
        pdf.setFillColor(HexColor("#24231F"))
        pdf.setFont("Times-Roman", 29)
        pdf.drawString(MARGIN, HEIGHT - 77, title)
        pdf.setFont("Helvetica", 10)
        pdf.drawString(MARGIN, HEIGHT - 98, edition)
        pdf.setStrokeColor(HexColor("#BC4333"))
        pdf.line(MARGIN, HEIGHT - 111, WIDTH - MARGIN, HEIGHT - 111)
        y = HEIGHT - 136
        for block in page.split("\n\n"):
            heading = block.startswith("## ")
            font, size, leading = ("Helvetica-Bold", 13.5, 19) if heading else ("Helvetica", 12.3, 16.2)
            pdf.setFont(font, size)
            for line in simpleSplit(block.removeprefix("## "), font, size, WIDTH - 2 * MARGIN):
                if y < 44:
                    raise ValueError(f"{title}, page {number}: text overlaps the footer")
                pdf.drawString(MARGIN, y, line)
                y -= leading
            y -= 2 if heading else 10
        pdf.setFont("Helvetica", 10)
        pdf.drawRightString(WIDTH - MARGIN, 21, f"{number} / {len(pages)}")
        pdf.showPage()
    pdf.save()


if __name__ == "__main__":
    for document in ("TermsOfService", "PrivacyPolicy"):
        render(document)
