"""Build Tata's two bundled simulator agreements from their English QA text."""

from pathlib import Path

from reportlab.lib.colors import HexColor
from reportlab.lib.utils import simpleSplit
from reportlab.pdfgen.canvas import Canvas


RESOURCES = Path(__file__).resolve().parents[2] / "Tata" / "Resources"
EDITION = "Local QA draft  |  December 8, 2026"
DOCUMENTS = {
    "TermsOfService": ("Terms of Service", [
        ("Using Tata", "These draft terms apply to testing the Tata drawing community. Use your own test account and keep its password private."),
        ("Your artwork", "You keep ownership of the drawings you create. Share only work that you made or have permission to share. When you publish work, you allow Tata to store and display it in the community."),
        ("Community conduct", "Respect other artists. Do not impersonate someone, harass people or share their private details without permission. Use drawings and messages that you are comfortable sharing with their intended audience."),
        ("Drafts and publication", "Saving a drawing keeps an editable draft on your device. Publishing is a separate action. Imported process films stay in your device library."),
    ]),
    "PrivacyPolicy": ("Privacy Policy", [
        ("Account and profile", "Tata uses Supabase to authenticate your email and password. Your session is stored in the device Keychain. Your display name, handle, bio and chosen portrait form your community profile."),
        ("Art and activity", "Published artwork and shared film comments can be read by others. Supabase stores shared likes and bookmarks with your account. Other artists can see the total likes on a shared film."),
        ("Messages", "Tata stores messages and their attachments to show conversation history. Direct conversations are available to their participants. Signed-in artists can read the Sketch circle group."),
        ("On your device", "Editable drafts and privately imported films stay in your account's device library. For this test, Tata records your account ID, the agreement revision and the acceptance time on this device."),
    ]),
}


def render(name, title, sections):
    page = Canvas(str(RESOURCES / f"TataQA{name}.pdf"), pagesize=(360, 580), invariant=1)
    page.setTitle(f"Tata | {title} | Local QA draft")
    page.setAuthor("Tata")
    page.setFillColor(HexColor("#FBF7EE"))
    page.rect(0, 0, 360, 580, fill=1, stroke=0)
    page.translate(0, 60)
    page.setFillColor(HexColor("#243AB2"))
    page.setFont("Times-Bold", 23)
    page.drawString(22, 478, "Tata")
    page.setFillColor(HexColor("#21211F"))
    page.setFont("Times-Roman", 32)
    page.drawString(22, 434, title)
    page.setFont("Helvetica", 10)
    page.drawString(22, 411, EDITION)
    page.setStrokeColor(HexColor("#C93D29"))
    page.line(22, 394, 338, 394)
    y = 365
    for heading, body in sections:
        page.setFont("Helvetica-Bold", 13)
        page.drawString(22, y, heading)
        y -= 17
        page.setFont("Helvetica", 12)
        for line in simpleSplit(body, "Helvetica", 12, 316):
            page.drawString(22, y, line)
            y -= 16
        y -= 15
    if y + 60 < 14:
        raise ValueError(f"{title} exceeds the page height")
    page.save()


if __name__ == "__main__":
    for name, (title, sections) in DOCUMENTS.items():
        render(name, title, sections)
