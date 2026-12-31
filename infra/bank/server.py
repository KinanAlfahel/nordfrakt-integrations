"""Simulated bank. Reads payment files (pain.001) and answers with status files (pain.002)."""

import os
import time
import xml.etree.ElementTree as ET
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(os.environ.get("BANK_FOLDER", "/bank"))
INBOX, OUTBOX = ROOT / "to-bank", ROOT / "from-bank"
SFTP_USER = 1001  # the Logic App's SFTP user must be able to read and delete the answers

PAIN001 = "urn:iso:std:iso:20022:tech:xsd:pain.001.001.03"
PAIN002 = "urn:iso:std:iso:20022:tech:xsd:pain.002.001.03"
NS = {"p": PAIN001}

# Made-up account that the bank refuses. AC04 is the ISO 20022 code for "closed account".
CLOSED_ACCOUNTS = {"00000042"}


def answer_payment(payment):
    """Returns the result and the pain.002 answer for one payment file."""
    root = ET.fromstring(payment)
    transfer = root.find(".//p:CdtTrfTxInf", NS)
    text = lambda element, path: element.findtext(path, namespaces=NS)
    account = text(transfer, "p:CdtrAcct/p:Id/p:Othr/p:Id")
    amount = transfer.find("p:Amt/p:InstdAmt", NS)
    refused = account in CLOSED_ACCOUNTS

    ET.register_namespace("", PAIN002)
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S")

    def add(parent, name, value=None, **attributes):
        element = ET.SubElement(parent, f"{{{PAIN002}}}{name}", attributes)
        element.text = value
        return element

    document = ET.Element(f"{{{PAIN002}}}Document")
    report = add(document, "CstmrPmtStsRpt")
    header = add(report, "GrpHdr")
    add(header, "MsgId", f"BANK-{text(root, './/p:MsgId')}")
    add(header, "CreDtTm", now)
    group = add(report, "OrgnlGrpInfAndSts")
    add(group, "OrgnlMsgId", text(root, ".//p:MsgId"))
    add(group, "OrgnlMsgNmId", "pain.001.001.03")
    payment_info = add(report, "OrgnlPmtInfAndSts")
    add(payment_info, "OrgnlPmtInfId", text(root, ".//p:PmtInfId"))
    status = add(payment_info, "TxInfAndSts")
    add(status, "OrgnlEndToEndId", text(transfer, "p:PmtId/p:EndToEndId"))
    add(status, "TxSts", "RJCT" if refused else "ACSC")
    if refused:
        reason = add(status, "StsRsnInf")
        add(add(reason, "Rsn"), "Cd", "AC04")
        add(reason, "AddtlInf", f"The account {account} is closed")
    original = add(status, "OrgnlTxRef")
    add(add(original, "Amt"), "InstdAmt", amount.text, Ccy=amount.get("Ccy"))
    add(original, "ReqdExctnDt", text(root, ".//p:ReqdExctnDt"))
    add(add(original, "RmtInf"), "Ustrd", text(transfer, "p:RmtInf/p:Ustrd"))
    add(add(original, "Cdtr"), "Nm", text(transfer, "p:Cdtr/p:Nm"))
    ET.indent(document)
    return "refused" if refused else "paid", ET.tostring(document, encoding="utf-8", xml_declaration=True)


def handle(file):
    try:
        result, answer = answer_payment(file.read_bytes())
    except Exception as error:
        # Perhaps the file is still being written, so wait a little before giving up
        if time.time() - file.stat().st_mtime < 10:
            return
        print("NOT A PAYMENT", file.name, error, flush=True)
        file.rename(ROOT / f"unreadable-{file.name}")
        return
    # Write next to the outbox and move the finished file in, so nobody reads half a file
    draft = ROOT / f"draft-{file.name}"
    draft.write_bytes(answer)
    if os.geteuid() == 0:
        os.chown(draft, SFTP_USER, 100)
    draft.rename(OUTBOX / file.name)
    file.unlink()
    print(result.upper(), file.name, flush=True)


if __name__ == "__main__":
    print("The bank is open", flush=True)
    while True:
        if INBOX.is_dir() and OUTBOX.is_dir():
            for file in sorted(INBOX.glob("*.xml")):
                handle(file)
        time.sleep(3)