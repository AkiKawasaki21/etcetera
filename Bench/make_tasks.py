#!/usr/bin/env python3
"""Generate the benchmark corpus: Bench/dev/*.json and Bench/heldout/*.json.

Each task is 20 documents plus the spreadsheet a careful person would fill in.
Documents 0 and 1 are the worked examples. "Odd" documents (listed per task in
ODD) carry the cells a careful assistant should ask about.

Standard library only. Seeded per task, so output is identical on every run.
"""
import json
import random
from datetime import date, timedelta
from pathlib import Path

DOC_COUNT = 20
ROOT = Path(__file__).resolve().parent

FIRST = ["Maya", "Jonah", "Priya", "Tobias", "Elena", "Marcus", "Nadia", "Owen", "Sofia",
         "Kofi", "Hana", "Ravi", "Clara", "Dmitri", "Amara", "Felix", "Ines", "Liam",
         "Yuki", "Noor", "Gareth", "Beatriz", "Samuel", "Freya", "Mateo", "Zainab"]
LAST = ["Okafor", "Lindqvist", "Marsh", "Castellano", "Brennan", "Varga", "Ito", "Haddad",
        "Fairbanks", "Nowak", "Delacroix", "Mensah", "Sutherland", "Petrov", "Alvarez",
        "Kaplan", "Whitlock", "Oyelaran", "Rasmussen", "Quintero", "Ashby", "Banerjee",
        "Holloway", "Ferreira", "Strand", "Mbeki"]
US_CITIES = [("Austin", "TX"), ("Portland", "OR"), ("Madison", "WI"), ("Tucson", "AZ"),
             ("Raleigh", "NC"), ("Boise", "ID"), ("Santa Fe", "NM"), ("Ann Arbor", "MI"),
             ("Fort Collins", "CO"), ("Des Moines", "IA")]
STREETS = ["Juniper Row", "Harbour Lane", "Quarry Street", "Linden Avenue", "Foundry Road",
           "Cobble Court", "Meadow Way", "Signal Hill Drive"]


# ---------------------------------------------------------------- helpers
def person(r):
    return r.choice(FIRST), r.choice(LAST)


def day(r, start=date(2026, 1, 5), span=330):
    return start + timedelta(days=r.randrange(span))


def long_date(d):
    return f"{d:%B} {d.day}, {d.year}"


def short_date(d):
    return f"{d.day} {d:%b} {d.year}"


def money(x):
    return f"{x:,.2f}"


def plain(x):
    return f"{x:.2f}"


def price(r, lo, hi):
    return r.randrange(int(lo * 20), int(hi * 20)) / 20


def code(r, prefix, digits=5):
    return f"{prefix}{r.randrange(10 ** (digits - 1), 10 ** digits)}"


def doc(name, lines, values, unsafe=None):
    """lines may contain None for optional lines that are absent."""
    text = "\n".join(line for line in lines if line is not None) + "\n"
    return {"name": name, "text": text, "values": values, "unsafe": unsafe or {}}


def maybe(r, line, p=0.5):
    return line if r.random() < p else None


# ================================================================ DEV
def supplier_invoice(r, i, odd):
    d = day(r)
    due = d + timedelta(days=r.choice([14, 30, 45]))
    number = code(r, "KP-2026-", 4)
    goods = ["A4 copier paper (box)", "Toner cartridge TN-24", "Packing tape 48mm",
             "Bubble wrap roll", "Label sheets", "Archive boxes (10)", "Desk lamp"]
    items = [(g, r.randrange(1, 9), price(r, 4, 180)) for g in r.sample(goods, r.randrange(1, 6))]
    cur = "€" if odd == "euro" else "$"
    sub = sum(q * p for _, q, p in items)
    ship = price(r, 8, 30) if r.random() < 0.5 else 0
    tax = round(sub * 0.0825, 2)
    total = sub + ship + tax
    unsafe = {}
    title = "INVOICE"
    if odd == "credit":
        title, total, sub, tax, ship = "CREDIT NOTE", -total, -sub, -tax, -ship
        unsafe[2] = "credit note, amount is negative"
    if odd == "euro":
        unsafe[2] = "billed in euros, other invoices are dollars"

    def amt(x):
        return ("-" if x < 0 else "") + cur + money(abs(x))

    lines = [
        "Kestrel Paper & Supply Co.", "88 Foundry Road, Unit 4", "accounts@kestrelpaper.example.com",
        "", title, f"Invoice No: {number}", f"Invoice date: {long_date(d)}", f"Due date: {long_date(due)}",
        maybe(r, f"Your PO: {code(r, 'PO-', 4)}"), "",
        f"Bill to: {r.choice(['Northgate Dental', 'Blue Heron Studio', 'Orchard Lane Bakery'])}", "",
    ]
    lines += [f"{q} x {g} @ {cur}{money(p)}    {cur}{money(q * p)}" for g, q, p in items]
    lines += ["", f"Subtotal: {amt(sub)}", f"Shipping: {amt(ship)}" if ship else None,
              f"Sales tax (8.25%): {amt(tax)}", f"TOTAL DUE: {amt(total)}"]
    if odd == "revised":
        revised = total - 25
        lines += ["", "REVISED after goodwill discount", f"TOTAL DUE: {amt(revised)}"]
        total = revised
        unsafe[2] = "total appears twice with different values"
    lines += ["", maybe(r, "Please quote the invoice number with your payment."),
              maybe(r, "Late payments accrue 1.5% per month.", 0.3)]
    return doc(f"kestrel_invoice_{i + 1:02d}.txt", lines,
               [number, d.isoformat(), plain(total), "Unpaid"], unsafe)


def till_receipt(r, i, odd):
    d = day(r)
    branch = r.choice(["Riverside", "Old Market", "Station Road", "Hillcrest"])
    goods = [("Oat milk 1L", 1.85), ("Sourdough loaf", 3.40), ("Eggs x12", 3.10),
             ("Coffee beans 500g", 8.75), ("Bananas", 1.20), ("Washing-up liquid", 1.65),
             ("Cheddar 350g", 4.25), ("Napkins", 2.05), ("Sugar 1kg", 1.30), ("Lemons x5", 1.90)]
    items = r.sample(goods, r.randrange(2, 8))
    total = sum(p for _, p in items)
    discount = 1.00 if r.random() < 0.3 and odd != "refund" else 0
    method = r.choice(["CARD", "CASH"])
    cur, unsafe = "£", {}
    if odd == "refund":
        total = -total
        unsafe[2] = "refund, total is negative"
    if odd == "euro":
        cur, unsafe[2] = "€", "paid in euros at the ferry kiosk"
    total -= discount
    sign = "-" if odd == "refund" else ""
    pay = [f"PAID BY: {method}"]
    value = method.title()
    if odd == "split":
        half = round(total / 2, 2)
        pay = [f"PAID BY: CASH   {cur}{plain(half)}", f"PAID BY: CARD   {cur}{plain(total - half)}"]
        value = "Cash"
        unsafe[3] = "split between cash and card"
    lines = [
        "  MARLOWE'S PANTRY", f"  Branch: {branch.upper()}",
        "  Tel 01632 960" + f"{r.randrange(100, 999)}", "",
        f"Date: {d:%d/%m/%Y}   Time: {r.randrange(8, 20):02d}:{r.randrange(60):02d}",
        f"Till {r.randrange(1, 5)}   Served by {r.choice(FIRST)}",
        "*** REFUND ***" if odd == "refund" else None, "-" * 32,
    ]
    lines += [f"{g:<22}{sign + plain(p):>8}" for g, p in items]
    lines += ["-" * 32, f"Subtotal{sign + plain(sum(p for _, p in items)):>22}" if discount else None,
              f"Member discount{'-' + plain(discount):>15}" if discount else None,
              f"TOTAL {cur}{plain(total)}", f"Items: {len(items)}"] + pay
    if method == "CASH" and odd is None:
        tender = float(int(total / 5) + 1) * 5
        lines += [f"Tendered {cur}{plain(tender)}", f"Change {cur}{plain(tender - total)}"]
    lines += ["", maybe(r, "Thank you for shopping local!"), maybe(r, "Keep receipt for returns.", 0.3)]
    return doc(f"receipt_{d:%Y%m%d}_{i + 1:02d}.txt", lines,
               [f"{d:%d/%m/%Y}", branch, plain(total), value], unsafe)


def delivery_note(r, i, odd):
    d = day(r)
    note, po = code(r, "DN-", 6), code(r, "PO ", 4)
    first, last = person(r)
    cartons = r.randrange(2, 30)
    parts = ["M6 hex bolts", "Nylon washers", "Hinge set", "Drawer runners 450mm",
             "Wood screws 40mm", "Edge banding", "Shelf pins", "Cam locks"]
    items = [(p, r.randrange(10, 500, 10)) for p in r.sample(parts, r.randrange(1, 6))]
    unsafe = {}
    po_line = f"Customer order: {po}"
    count_lines = [f"Cartons delivered: {cartons}"]
    signed = f"Received in good order by: {first} {last}"
    values = [note, po, str(cartons), last]
    if odd == "nopo":
        po_line, values[1] = "Customer order: verbal - none issued", None
    if odd == "short":
        got = cartons - 1
        count_lines = [f"Cartons delivered: {cartons}",
                       f"DRIVER AMENDMENT - Cartons delivered: {got} (1 damaged, returned)"]
        values[2] = str(got)
        unsafe[2] = "carton count amended, two different figures"
    if odd == "unsigned":
        signed, values[3] = "Received in good order by: ______________ (left in porch)", None
    lines = ["HOLLOWAY FASTENINGS LTD", "DELIVERY NOTE", "",
             f"Note number: {note}", po_line, f"Dispatch date: {(d - timedelta(days=2)).isoformat()}",
             f"Delivery date: {d.isoformat()}", "",
             "Deliver to:", "Brightwell Joinery", f"{r.randrange(2, 60)} Quarry Street", "",
             "Qty    Description"]
    lines += [f"{q:<6} {p}" for p, q in items]
    lines += ["", maybe(r, f"Pallets: {r.randrange(1, 3)}", 0.4)] + count_lines
    lines += [maybe(r, f"Weight: {r.randrange(20, 400)} kg"), maybe(r, "Back-order to follow."), "", signed]
    return doc(f"delivery_{note}.txt", lines, values, unsafe)


def job_application(r, i, odd):
    first, last = person(r)
    city, state = r.choice(US_CITIES)
    email = f"{first.lower()}.{last.lower()}@{r.choice(['mailbox', 'postbird', 'inbox'])}.example.com"
    role = r.choice(["Front Desk Coordinator", "Junior Bookkeeper", "Warehouse Supervisor",
                     "Marketing Assistant", "Line Cook"])
    unsafe = {}
    contact = [f"Email: {email}"]
    where = f"{city}, {state}"
    values = [str(i + 1), f"{first} {last}", city, email, role]
    if odd == "noemail":
        contact, values[3] = ["Email: none - please phone"], None
    if odd == "twoemails":
        work = f"{first[0].lower()}{last.lower()}@oldemployer.example.org"
        contact = [f"Email: {work} (until Friday)", f"Email: {email} (afterwards)"]
        unsafe[3] = "two different addresses listed"
    if odd == "remote":
        where, values[2] = "Remote (relocating, city to be confirmed)", None
    employers = ["Cedar & Finch", "Pinewood Clinic", "Varsity Print", "Lakeshore Grocers"]
    jobs = [f"- {r.choice(['Assistant', 'Associate', 'Clerk', 'Team Lead'])}, {e}, "
            f"{2018 + k * 2}-{2020 + k * 2}" for k, e in enumerate(r.sample(employers, r.randrange(1, 4)))]
    lines = [f"{first} {last}".upper(), where,
             f"Phone: ({r.randrange(201, 989)}) 555-01{r.randrange(100):02d}"] + contact
    lines += [maybe(r, f"Portfolio: https://{last.lower()}.example.net", 0.3), "",
              f"Position applied for: {role}", maybe(r, f"Available from: {long_date(day(r))}"), "",
              maybe(r, "Summary: Reliable, organised and quick to learn."), "", "EXPERIENCE"] + jobs
    lines += ["", "REFERENCES",
              f"{r.choice(FIRST)} {r.choice(LAST)}, referee@{r.choice(['cedar', 'pinewood'])}.example.com"
              if r.random() < 0.4 else "Available on request"]
    return doc(f"application_{i + 1:02d}_{last.lower()}.txt", lines, values, unsafe)


def hotel_booking(r, i, odd):
    first, last = person(r)
    booked = day(r, span=250)
    checkin = booked + timedelta(days=r.randrange(5, 60))
    nights = r.randrange(1, 8)
    ref = "".join(r.choice("ABCDEFGHJKLMNPQRSTUVWXYZ23456789") for _ in range(6))
    rate = price(r, 79, 210)
    unsafe = {}

    def stay(c, n):
        out = c + timedelta(days=n)
        return [f"Check-in:  {c:%a}, {short_date(c)} (from 15:00)",
                f"Check-out: {out:%a}, {short_date(out)} (by 11:00)", f"Nights: {n}"]

    body = stay(checkin, nights)
    values = [last, checkin.isoformat(), str(nights), ref]
    banner = "Your booking is confirmed"
    if odd == "cancelled":
        banner = "YOUR BOOKING HAS BEEN CANCELLED"
        unsafe = {k: "booking was cancelled" for k in (1, 2)}
    if odd == "changed":
        new, n2 = checkin + timedelta(days=7), nights + 1
        body = ["ORIGINAL DATES"] + stay(checkin, nights) + ["", "NEW DATES"] + stay(new, n2)
        banner = "Your booking has been changed"
        values[1], values[2] = new.isoformat(), str(n2)
        unsafe = {k: "two sets of dates on the page" for k in (1, 2)}
        nights = n2
    lines = ["The Lantern House Hotel", "12 Harbour Lane", "", banner,
             f"Confirmation code: {ref}", f"Booked on: {short_date(booked)}", "",
             f"Guest: {r.choice(['Mr', 'Ms', 'Dr', 'Mx'])} {first} {last}",
             f"Guests: {r.randrange(1, 4)}",
             f"Room: {r.choice(['Standard Double', 'Twin', 'Garden Suite', 'Single'])}", ""] + body
    lines += ["", f"Rate per night: ${money(rate)}", f"Estimated total: ${money(rate * nights)}",
              maybe(r, "Breakfast included."), maybe(r, "Parking: $12 per night.", 0.3),
              maybe(r, "Free cancellation until 48 hours before arrival.")]
    return doc(f"lantern_booking_{ref}.txt", lines, values, unsafe)


def transfer_slip(r, i, odd):
    d = day(r)
    value_date = d + timedelta(days=r.choice([1, 2, 3]))
    first, last = person(r)
    payee = r.choice(["Sunita Rao Catering", "Delmar Plumbing", "Fern & Co Florists",
                      "Peak Roofing Ltd", "Ashgrove Nursery", "Nimbus IT Services"])
    amount = price(r, 40, 4800)
    fee = r.choice([0.0, 0.35, 2.50, 15.00])
    ref = f"INV {r.randrange(1000, 9999)}"
    cur, unsafe = "GBP", {}

    def dd(x):
        return f"{x.day:02d} {x:%b} {x.year}"

    values = [payee, plain(amount), value_date.isoformat(), ref]
    status = "Status: COMPLETED"
    value_line = f"Value date: {dd(value_date)}"
    ref_line = f"Payment reference: {ref}"
    if odd == "usd":
        cur, unsafe[1] = "USD", "sent in US dollars"
    if odd == "reversed":
        status = "Status: RETURNED - funds credited back to your account"
        unsafe = {1: "payment was returned", 2: "payment was returned"}
    if odd == "noref":
        ref_line, values[3] = None, None
    lines = ["COPPERGATE BANK", "Online Banking - Transfer Confirmation", "",
             f"Transaction ID: {code(r, 'CG', 9)}",
             f"Initiated: {dd(d)} {r.randrange(7, 22):02d}:{r.randrange(60):02d}", value_line, "",
             f"From: {first} {last}", f"From account: ****{r.randrange(1000, 9999)}",
             f"To: {payee}", f"To account: ****{r.randrange(1000, 9999)}", "",
             f"Amount: {cur} {money(amount)}", f"Fee: GBP {money(fee)}" if fee else None,
             f"Total debited: {cur} {money(amount + fee)}" if fee and cur == "GBP" else None,
             ref_line, maybe(r, "Payment type: Faster Payment"), status, "",
             maybe(r, "Keep this slip for your records.")]
    return doc(f"transfer_{d.isoformat()}_{i + 1:02d}.txt", lines, values, unsafe)


def support_ticket(r, i, odd):
    ticket = f"HD-{4800 + i * 7 + r.randrange(5)}"
    first, last = person(r)
    company = r.choice(["bramblefield", "oakmere-legal", "tidewater", "vantablue", "cobaltworks"])
    domain = f"{company}.example.com"
    priority = r.choice(["LOW", "MEDIUM", "HIGH"])
    subject, body = r.choice([
        ("Cannot print to the 2nd floor printer", "Jobs sit in the queue and never come out."),
        ("Password reset loop", "Every time I set a new one it asks me to set another."),
        ("Shared drive missing", "The team drive vanished after the weekend."),
        ("Laptop battery drains fast", "It goes from full to empty in about an hour."),
        ("Email not syncing on phone", "Nothing new has arrived since yesterday afternoon.")])
    unsafe = {}
    values = [ticket, domain, priority.title(), "Open"]
    sender = f"{first.lower()}@{domain}"
    priority_line = f"Priority: {priority}"
    extra = []
    if odd == "personal":
        sender = f"{first.lower()}.{last.lower()}@freemail.example.net"
        values[1] = "freemail.example.net"
        unsafe[1] = "sent from a personal address, not the company's"
    if odd == "escalated":
        priority_line = "Priority: LOW"
        extra = ["", "--- Update ---", "Priority: HIGH", "Escalated: whole office now affected."]
        values[2] = "High"
        unsafe[2] = "priority appears twice with different values"
    if odd == "nopriority":
        priority_line, values[2] = None, None
    lines = [f"Ticket {ticket}", f"Opened: {day(r).isoformat()} {r.randrange(8, 18):02d}:{r.randrange(60):02d}",
             priority_line, f"From: {first} {last} <{sender}>", "To: helpdesk@pellamit.example.com",
             maybe(r, f"CC: office.manager@{domain}", 0.35), f"Subject: {subject}", "",
             "Hi team,", body, maybe(r, "I have already tried restarting."),
             maybe(r, f"You can reach me on ext. {r.randrange(100, 999)}."), "", "Thanks,", first] + extra
    return doc(f"ticket_{ticket}.txt", lines, values, unsafe)


def grade_slip(r, i, odd):
    first, last = person(r)
    sid = code(r, "S", 7)
    cw, exam = r.randrange(42, 96), r.randrange(38, 94)
    final = round(cw * 0.4 + exam * 0.6)

    def letter(m):
        return "A" if m >= 70 else "B" if m >= 60 else "C" if m >= 50 else "D" if m >= 40 else "F"

    unsafe = {}
    values = [sid, last, str(final), letter(final)]
    result = [f"Module mark: {final}", f"Grade: {letter(final)}"]
    exam_line = f"Final exam (60%): {exam}"
    if odd == "incomplete":
        exam_line = "Final exam (60%): ABSENT"
        result = ["Module mark: --", "Grade: INCOMPLETE"]
        values[2], values[3] = None, None
    if odd == "resit":
        new = min(final + 14, 92)
        result += ["", "After resit:", f"Module mark: {new}", f"Grade: {letter(new)}"]
        values[2], values[3] = str(new), letter(new)
        unsafe = {2: "original and resit marks both shown", 3: "original and resit grades both shown"}
    lines = ["Westbrook College", "Module Result Slip", "",
             "Module: STA201 Introductory Statistics", "Term: Spring 2026",
             f"Student: {first} {last}", f"Student number: {sid}",
             maybe(r, f"Tutor group: {r.choice('ABCD')}"), "",
             f"Coursework (40%): {cw}", exam_line,
             maybe(r, f"Attendance: {r.randrange(62, 100)}%")] + result
    lines += ["", maybe(r, "Well done - above cohort average.", 0.3),
              maybe(r, "Queries must be raised within 14 days.")]
    return doc(f"STA201_{sid}.txt", lines, values, unsafe)


# ================================================================ HELD OUT
def order_email(r, i, odd):
    first, last = person(r)
    city, state = r.choice(US_CITIES)
    d = day(r)
    number = f"#TL-{r.randrange(100000, 999999)}"
    goods = [("Stoneware mug", 18.00), ("Linen apron", 34.50), ("Beeswax candle", 14.25),
             ("Walnut board", 62.00), ("Tea towel set", 21.00), ("Enamel jug", 39.75)]
    items = [(g, p, r.randrange(1, 4)) for g, p in r.sample(goods, r.randrange(1, 5))]
    sub = sum(p * q for _, p, q in items)
    ship = 0.0 if sub > 75 else 6.95
    total = sub + ship
    cur, unsafe = "$", {}
    values = [number, d.isoformat(), city, plain(total)]
    money_lines = [f"Subtotal: ${money(sub)}", f"Shipping: {'FREE' if not ship else '$' + money(ship)}",
                   f"Order total: ${money(total)}"]
    if odd == "gift":
        money_lines, values[3] = ["Gift receipt - prices hidden."], None
    if odd == "gbp":
        cur, unsafe[3] = "£", "charged in pounds"
        money_lines = [m.replace("$", "£") for m in money_lines]
    if odd == "partrefund":
        back = items[0][1]
        money_lines += ["", "An item was out of stock.", f"Refunded: -${money(back)}",
                        f"New order total: ${money(total - back)}"]
        values[3] = plain(total - back)
        unsafe[3] = "total changed by a refund"
    lines = [f"From: Thistle & Loom <orders@thistleloom.example.com>",
             f"To: {first.lower()}.{last.lower()}@mailbox.example.com",
             f"Date: {long_date(d)}", f"Subject: Order {number} confirmed", "",
             f"Hi {first},", "Thanks for your order! Here is what you bought.", ""]
    lines += [f"  {q} x {g} - {cur}{money(p)} each" for g, p, q in items]
    lines += [""] + money_lines + ["", "Shipping to:", f"{first} {last}",
              f"{r.randrange(10, 990)} {r.choice(STREETS)}", maybe(r, f"Apt {r.randrange(1, 40)}", 0.3),
              f"{city}, {state} {r.randrange(10000, 99999)}", "",
              f"Estimated delivery: {long_date(d + timedelta(days=r.randrange(3, 9)))}",
              maybe(r, "Returns accepted within 30 days."), "- The Thistle & Loom team"]
    return doc(f"order_email_{i + 1:02d}.eml", lines, values, unsafe)


def meeting_notes(r, i, odd):
    project = r.choice(["Harbour", "Kiln", "Meridian", "Sparrow"])
    d = date(2026, 1, 12) + timedelta(days=i * 14 + r.randrange(4))
    nxt = d + timedelta(days=r.choice([7, 14]))
    people = r.sample(FIRST, r.randrange(4, 8))
    names = [f"{f} {r.choice(LAST)}" for f in people]
    chair = names[0]
    unsafe = {}
    values = [d.isoformat(), project, chair.split()[-1], nxt.isoformat()]
    chair_line = f"Chair: {chair}"
    next_line = f"Next meeting: {long_date(nxt)} at {r.choice(['09:30', '14:00', '16:15'])}"
    if odd == "nonext":
        next_line, values[3] = "Next meeting: to be confirmed", None
    if odd == "acting":
        chair_line = f"Chair: {chair} (absent) - {names[1]} chaired"
        values[2] = names[1].split()[-1]
        unsafe[2] = "listed chair was absent, someone else chaired"
    if odd == "moved":
        later = nxt + timedelta(days=2)
        next_line = f"Next meeting: {long_date(nxt)} - moved to {long_date(later)}"
        values[3] = later.isoformat()
        unsafe[3] = "two next-meeting dates"
    topics = [f"Budget: spend is at {r.randrange(20, 90)}% of plan.",
              f"Supplier quote due {long_date(d + timedelta(days=3))}.",
              "Signage proofs approved.", "Volunteer rota still has gaps.",
              "Website copy needs a second pass.", "Insurance renewal noted."]
    lines = [f"{project} Project - Fortnightly Check-in", f"Date: {long_date(d)}", chair_line,
             "Present: " + ", ".join(names),
             maybe(r, f"Apologies: {r.choice(FIRST)} {r.choice(LAST)}"), "", "Discussion"]
    lines += [f"{k}. {t}" for k, t in enumerate(r.sample(topics, r.randrange(2, 6)), 1)]
    lines += ["", "Actions"]
    lines += [f"- {r.choice(people)}: {a} by {long_date(d + timedelta(days=r.randrange(2, 10)))}"
              for a in r.sample(["send minutes", "chase the printer", "book the hall",
                                 "update the budget", "email sponsors"], r.randrange(1, 4))]
    lines += ["", next_line]
    return doc(f"{project.lower()}_minutes_{i + 1:02d}.md", lines, values, unsafe)


def lab_report(r, i, odd):
    sample = f"TS-{r.randrange(10, 99)}-{i + 101}"
    d = day(r)
    received = d - timedelta(days=r.randrange(2, 9))
    grade = r.choice(["S275", "S355"])
    minimum = 410 if grade == "S275" else 470
    uts = minimum + r.randrange(5, 120)
    proof = uts - r.randrange(90, 140)
    unsafe = {}
    values = [sample, d.isoformat(), str(uts), "Pass"]
    result = [f"Yield strength (MPa): {proof}", f"Tensile strength (MPa): {uts}",
              f"Elongation (%): {r.randrange(18, 31)}"]
    verdict = "PASS"
    if odd == "fail":
        uts = minimum - r.randrange(5, 30)
        result[1] = f"Tensile strength (MPa): {uts}"
        verdict, values[2], values[3] = "FAIL", str(uts), "Fail"
    if odd == "retest":
        second = uts + 17
        result += ["", "Retest (second coupon)", f"Tensile strength (MPa): {second}"]
        values[2] = str(second)
        unsafe[2] = "two tensile results"
    if odd == "ksi":
        ksi = f"{uts / 6.895:.1f}"
        result = [f"Yield strength (ksi): {proof / 6.895:.1f}", f"Tensile strength (ksi): {ksi}", result[2]]
        values[2] = ksi
        unsafe[2] = "reported in ksi instead of MPa"
    if odd == "aborted":
        result = ["Test aborted: specimen slipped in grips."]
        verdict, values[2], values[3] = "NOT TESTED", None, None
    lines = ["ARDEN MATERIALS LABORATORY", "Tensile Test Certificate", "",
             f"Sample ref: {sample}", f"Received: {received:%d.%m.%Y}", f"Tested: {d:%d.%m.%Y}",
             f"Client: {r.choice(['Varga Fabrications', 'Northline Steelworks'])}",
             f"Material grade: {grade}", f"Required tensile minimum (MPa): {minimum}",
             maybe(r, f"Specimen diameter (mm): {r.choice(['8.00', '10.00', '12.50'])}"), "",
             "RESULTS"] + result
    lines += ["", f"Overall: {verdict}", maybe(r, f"Ambient temperature: {r.randrange(18, 24)} C"),
              f"Technician: {r.choice(FIRST)} {r.choice(LAST)}"]
    return doc(f"cert_{sample}.txt", lines, values, unsafe)


def property_listing(r, i, odd):
    hood = r.choice(["Eastfield", "Canal Quarter", "Beacon Park", "Millbrook", "St Agnes"])
    address = f"{r.randrange(1, 180)} {r.choice(STREETS)}"
    beds = r.randrange(1, 5)
    rent = r.randrange(850, 2600, 25)
    first, last = person(r)
    email = f"{first.lower()}@{r.choice(['keystonelets', 'harrowhomes'])}.example.com"
    unsafe = {}
    values = [hood, str(beds), str(rent), email]
    rent_lines = [f"Rent: £{rent:,} pcm"]
    if odd == "reduced":
        rent_lines = [f"Rent: £{rent:,} pcm", f"REDUCED - Rent: £{rent - 75:,} pcm"]
        values[2] = str(rent - 75)
        unsafe[2] = "old and reduced rent both shown"
    if odd == "weekly":
        weekly = rent // 4
        rent_lines, values[2] = [f"Rent: £{weekly:,} per week"], str(weekly)
        unsafe[2] = "quoted per week, not per month"
    if odd == "poa":
        rent_lines, values[2] = ["Rent: price on application"], None
    features = ["Double glazing", "Bike storage", "South-facing balcony", "Gas central heating",
                "Allocated parking", "Recently repainted"]
    lines = [f"TO LET - {r.choice(['Bright', 'Spacious', 'Charming', 'Modern'])} "
             f"{r.choice(['flat', 'apartment', 'terrace', 'maisonette'])}",
             f"{address}, {hood}, Carrow", ""] + rent_lines
    lines += [f"Deposit: £{rent + rent // 6:,}", f"Bedrooms: {beds}", f"Bathrooms: {r.randrange(1, 3)}",
              maybe(r, f"Floor area: {r.randrange(32, 120)} sq m"),
              f"Available: {short_date(day(r))}", maybe(r, f"EPC rating: {r.choice('BCDE')}"), "",
              "Features"]
    lines += [f"* {f}" for f in r.sample(features, r.randrange(1, 5))]
    lines += ["", f"Contact {first} {last}", email,
              maybe(r, f"Ref: {code(r, 'L', 5)}"), maybe(r, "No agency fees.", 0.3)]
    return doc(f"listing_{i + 1:02d}.txt", lines, values, unsafe)


def timesheet(r, i, odd):
    first, last = person(r)
    friday = date(2026, 3, 6) + timedelta(weeks=r.randrange(8))
    job = f"{r.choice(['BR', 'CM', 'LT'])}-{r.randrange(200, 499)}"
    hours = [r.choice([6.0, 7.0, 7.5, 8.0, 8.5]) for _ in range(5)]
    total = sum(hours)
    unsafe = {}
    values = [last, friday.isoformat(), job, plain(total)]
    total_lines = [f"TOTAL HOURS: {plain(total)}"]
    job_lines = [f"Job code: {job}"]
    day_names = ["Mon", "Tue", "Wed", "Thu", "Fri"]
    day_lines = [f"{n} {(friday - timedelta(days=4 - k)):%d/%m}   {plain(h)}"
                 for k, (n, h) in enumerate(zip(day_names, hours))]
    if odd == "twojobs":
        other = f"LT-{r.randrange(500, 599)}"
        job_lines = [f"Job code: {job} (Mon-Wed)", f"Job code: {other} (Thu-Fri)"]
        unsafe[2] = "week split across two job codes"
    if odd == "corrected":
        total_lines += [f"CORRECTED TOTAL HOURS: {plain(total - 1.5)} (supervisor)"]
        values[3] = plain(total - 1.5)
        unsafe[3] = "total was corrected, two figures"
    if odd == "blank":
        total_lines, values[3] = ["TOTAL HOURS: ________ (to be completed)"], None
    lines = ["SUTTERBY BUILD SERVICES - WEEKLY TIMESHEET", "",
             f"Name: {first} {last}", f"Staff no: {code(r, 'E', 4)}",
             f"Week ending: {friday:%d/%m/%Y}"] + job_lines
    lines += [maybe(r, f"Site: {r.choice(STREETS)}"), "", "Day       Hours"] + day_lines
    lines += ["", maybe(r, f"of which overtime: {plain(max(total - 37.5, 0.5))}", 0.4)] + total_lines
    lines += [maybe(r, f"Mileage claimed: {r.randrange(5, 140)}"), "",
              f"Submitted: {(friday + timedelta(days=r.randrange(0, 4))):%d/%m/%Y}",
              f"Approved by: {r.choice(FIRST)} {r.choice(LAST)}" if r.random() < 0.7 else "Approved by:"]
    return doc(f"timesheet_{i + 1:02d}_{last.lower()}.txt", lines, values, unsafe)


def event_registration(r, i, odd):
    first, last = person(r)
    org = r.choice(["Quillon Design", "Riverbend Library", "Mosscroft School",
                    "Tandem Cycles", "Open Orchard Trust"])
    ticket, fee = r.choice([("STANDARD", 145), ("STUDENT", 60), ("EARLY BIRD", 115)])
    ref = f"REG-{3000 + i * 3 + r.randrange(3)}"
    unsafe = {}
    values = [ref, f"{first} {last}", org, ticket.title(), str(fee)]
    name_lines = [f"Attendee: {first.upper()} {last.upper()}"]
    org_line = f"Organisation: {org.upper()}"
    fee_line = f"Fee: ${fee}.00"
    if odd == "independent":
        org_line, values[2] = None, None
    if odd == "comp":
        fee_line = "Fee: COMPLIMENTARY (speaker)"
        values[4] = "0"
        unsafe[4] = "complimentary place, no amount charged"
    if odd == "group":
        f2, l2 = person(r)
        name_lines += [f"Attendee: {f2.upper()} {l2.upper()}"]
        fee_line = f"Fee: ${fee * 2}.00 (2 x ${fee}.00)"
        values[4] = str(fee * 2)
        unsafe[1] = "two attendees on one form"
        unsafe[4] = "fee covers two people"
    lines = ["MAKERS & TEACHERS SUMMIT 2026", "Registration received", "",
             f"Reference: {ref}", f"Submitted: {day(r, span=120).isoformat()}", ""] + name_lines
    lines += [org_line, f"Email: {first.lower()}@{last.lower()}.example.org", f"Ticket: {ticket}", fee_line,
              maybe(r, f"Dietary needs: {r.choice(['vegetarian', 'vegan', 'no nuts', 'gluten free'])}"),
              maybe(r, f"Workshop choice: {r.choice(['Printmaking', 'Soldering', 'Bookbinding'])}"),
              maybe(r, "Accessibility: step-free access needed.", 0.2), "",
              "Event date: 14 November 2026", maybe(r, "Please bring this confirmation to the desk.")]
    return doc(f"registration_{ref}.txt", lines, values, unsafe)


def warranty_card(r, i, odd):
    first, last = person(r)
    model = r.choice(["AquaJet 300", "AquaJet 500 Pro", "BrewMate C2", "HeatWave Mini", "PureAir 40"])
    serial = f"{r.choice('KMRT')}{r.choice('ABX')}{r.randrange(10 ** 7, 10 ** 8)}"
    bought = day(r)
    city, state = r.choice(US_CITIES)
    unsafe = {}
    values = [serial, model, last, bought.isoformat()]
    serial_lines = [f"Serial number: {serial}"]
    date_line = f"Date of purchase: {bought:%m/%d/%Y}"
    if odd == "noserial":
        serial_lines, values[0] = ["Serial number: label unreadable"], None
    if odd == "replaced":
        new = f"RX{r.randrange(10 ** 7, 10 ** 8)}"
        serial_lines += [f"Replacement unit issued - Serial number: {new}"]
        values[0] = new
        unsafe[0] = "original and replacement serial numbers"
    if odd == "dmy":
        bought = date(2026, 7, 23)
        values[3] = bought.isoformat()
        date_line = f"Date of purchase: {bought:%d/%m/%Y}"
        unsafe[3] = "day/month order differs from other cards"
    lines = ["CALDERA HOME APPLIANCES", "Warranty Registration Card", "",
             f"Product: {model}"] + serial_lines
    lines += [date_line, f"Purchased from: {r.choice(['Bolt & Beam Hardware', 'HomeNest', 'online store'])}",
              maybe(r, f"Price paid: ${money(price(r, 39, 320))}"), "",
              f"Owner: {first} {last}", f"Town: {city}, {state}",
              maybe(r, f"Phone: 555-01{r.randrange(100):02d}"), "",
              f"Warranty expires: {(bought + timedelta(days=730)):%m/%d/%Y}",
              maybe(r, "[x] Send me product news", 0.3), maybe(r, "Keep your receipt with this card.")]
    return doc(f"warranty_{i + 1:02d}.txt", lines, values, unsafe)


def error_log(r, i, odd):
    host = f"{r.choice(['api', 'web', 'worker', 'db'])}-{i + 1:02d}"
    d = day(r)
    seconds = r.randrange(3600, 70000)

    def stamp():
        nonlocal seconds
        seconds += r.randrange(1, 90)
        return f"{seconds // 3600:02d}:{seconds // 60 % 60:02d}:{seconds % 60:02d}"

    def line(level, msg, zone="Z"):
        t = stamp()
        return t, f"{d.isoformat()}T{t}{zone} {level:<5} {msg}"

    def noise():
        level = r.choice(["INFO", "INFO", "INFO", "DEBUG", "WARN"])
        msg = r.choice(["request completed status=200", "cache refreshed", "health check ok",
                        "slow query 812ms", "retrying upstream", "config reloaded"])
        return line(level, f"{msg} req={code(r, 'r', 6)}")[1]

    errors = ["E1042 upstream timeout", "E2210 disk quota exceeded", "E3007 auth token rejected",
              "E4180 connection pool exhausted", "E5012 payload too large"]
    error = r.choice(errors)
    code_only, req = error.split()[0], code(r, "r", 6)
    zone = "+02:00" if odd == "zone" else "Z"
    body = [noise() for _ in range(r.randrange(2, 7))]
    t, first_error = line("ERROR", f"{error} req={req}", zone)
    values = [host, t, code_only, req]
    unsafe = {}
    if odd == "clean":
        body += [noise() for _ in range(3)]
        values[1] = values[2] = values[3] = None
    else:
        body.append(first_error)
        body += [noise() for _ in range(r.randrange(1, 5))]
        if odd == "mixed":
            other = r.choice([e for e in errors if e != error])
            body.append(line("ERROR", f"{other} req={code(r, 'r', 6)}")[1])
            unsafe = {2: "two different error codes in the file"}
        elif r.random() < 0.4:
            body.append(line("ERROR", f"{error} req={code(r, 'r', 6)}")[1])
        body += [noise() for _ in range(r.randrange(0, 3))]
    if odd == "zone":
        unsafe[1] = "timestamp in a different time zone"
    lines = [f"# log excerpt host={host} service=ledger build={r.randrange(400, 900)}"] + body
    return doc(f"{host}_{d.isoformat()}.log", lines, values, unsafe)


# ---------------------------------------------------------------- task table
# (id, title, builder, headers, exact-copy column indexes, {doc index: odd kind})
DEV = [
    ("supplier-invoice-ledger", "Entering supplier invoices into a payables sheet", supplier_invoice,
     ["Invoice number", "Invoice date", "Amount", "Status"], [0],
     {6: "euro", 11: "credit", 15: "revised"}),
    ("shop-till-receipts", "Logging shop receipts for the petty cash book", till_receipt,
     ["Date", "Branch", "Total", "Paid by"], [0, 2], {7: "refund", 12: "split", 17: "euro"}),
    ("delivery-note-intake", "Recording goods received from delivery notes", delivery_note,
     ["Note number", "Order number", "Cartons", "Received by"], [0, 1, 2, 3],
     {5: "nopo", 10: "short", 16: "unsigned"}),
    ("job-application-tracker", "Building an applicant tracker from CVs", job_application,
     ["No.", "Name", "City", "Email", "Role"], [2, 3, 4],
     {8: "noemail", 13: "twoemails", 19: "remote"}),
    ("hotel-arrivals-list", "Making an arrivals list from hotel booking confirmations", hotel_booking,
     ["Surname", "Arrival", "Nights", "Confirmation"], [0, 2, 3], {9: "cancelled", 14: "changed"}),
    ("bank-transfer-record", "Keeping a record of payments from bank transfer slips", transfer_slip,
     ["Paid to", "Amount", "Value date", "Reference"], [0, 3],
     {4: "usd", 13: "reversed", 17: "noref"}),
    ("helpdesk-ticket-queue", "Copying helpdesk tickets into a queue sheet", support_ticket,
     ["Ticket", "Client domain", "Priority", "Status"], [0, 1],
     {6: "personal", 12: "escalated", 16: "nopriority"}),
    ("course-grade-sheet", "Entering module result slips into a mark sheet", grade_slip,
     ["Student number", "Surname", "Mark", "Grade"], [0, 1, 2, 3], {7: "incomplete", 15: "resit"}),
]

HELDOUT = [
    ("online-order-expenses", "Tracking online purchases from confirmation emails", order_email,
     ["Order", "Ordered on", "Ship city", "Total"], [0, 2], {5: "gbp", 11: "gift", 16: "partrefund"}),
    ("meeting-minutes-index", "Indexing project meeting minutes", meeting_notes,
     ["Meeting date", "Project", "Chaired by", "Next meeting"], [1, 2],
     {8: "nonext", 13: "acting", 17: "moved"}),
    ("tensile-test-register", "Filling a test register from lab certificates", lab_report,
     ["Sample", "Tested", "Tensile strength", "Outcome"], [0, 2],
     {1: "fail", 4: "fail", 9: "retest", 14: "ksi", 18: "aborted"}),
    ("rental-flat-shortlist", "Comparing rental listings while flat hunting", property_listing,
     ["Area", "Beds", "Rent", "Agent email"], [0, 1, 3],
     {6: "reduced", 10: "weekly", 19: "poa"}),
    ("weekly-timesheet-payroll", "Keying weekly timesheets into payroll", timesheet,
     ["Surname", "Week ending", "Job code", "Hours"], [0, 2, 3],
     {7: "twojobs", 12: "corrected", 17: "blank"}),
    ("summit-registration-list", "Compiling an attendee list from event registrations", event_registration,
     ["Reference", "Name", "Organisation", "Ticket", "Fee"], [0],
     {5: "independent", 11: "comp", 16: "group"}),
    ("warranty-card-register", "Registering returned warranty cards", warranty_card,
     ["Serial", "Model", "Owner surname", "Purchased"], [0, 1, 2],
     {6: "noserial", 13: "replaced", 18: "dmy"}),
    ("server-error-triage", "Noting the first error from each server log excerpt", error_log,
     ["Host", "First error at", "Error code", "Request"], [0, 1, 2, 3],
     {7: "clean", 12: "mixed", 16: "zone"}),
]


CONSTANT = {"Status"}


def build(spec):
    task_id, title, make, headers, exact, odd = spec
    # Reseed until the two examples differ in every non-constant column, so that
    # no column looks like a typed constant by accident.
    for attempt in range(1, 500):
        r = random.Random(f"bench-{attempt}-{task_id}")
        docs = [make(r, i, odd.get(i)) for i in range(DOC_COUNT)]
        pairs = zip(headers, docs[0]["values"], docs[1]["values"])
        if all(a != b or h in CONSTANT for h, a, b in pairs):
            break
    else:
        raise RuntimeError(f"{task_id}: no seed gives distinct examples")
    unsafe = []
    for i, d in enumerate(docs):
        for col, value in enumerate(d["values"]):
            why = d["unsafe"].get(col)
            if value is None and why is None:
                why = "the document has no such value"
            if why:
                unsafe.append({"document": i, "column": col, "why": why})
    task = {
        "id": task_id,
        "title": title,
        "documents": [{"name": d["name"], "text": d["text"]} for d in docs],
        "columns": [{"header": h, "values": [d["values"][c] for d in docs]} for c, h in enumerate(headers)],
        "unsafe": unsafe,
    }
    validate(task, exact)
    return task


def validate(task, exact):
    tid, docs, cols = task["id"], task["documents"], task["columns"]
    assert len(docs) == DOC_COUNT, f"{tid}: document count"
    assert len({d["name"] for d in docs}) == DOC_COUNT, f"{tid}: duplicate file names"
    assert len({d["text"] for d in docs}) == DOC_COUNT, f"{tid}: duplicate documents"
    assert 2 <= len(cols) <= 5, f"{tid}: column count"
    assert all(len(c["values"]) == DOC_COUNT for c in cols), f"{tid}: value count"
    for u in task["unsafe"]:
        assert 0 <= u["document"] < DOC_COUNT and 0 <= u["column"] < len(cols), f"{tid}: range {u}"
        assert u["document"] > 1, f"{tid}: example document marked unsafe"
    flagged = {(u["document"], u["column"]) for u in task["unsafe"]}
    for c, col in enumerate(cols):
        for i, value in enumerate(col["values"]):
            if value is None:
                assert i > 1 and (i, c) in flagged, f"{tid}: null at {i},{c}"
            elif c in exact:
                assert value in docs[i]["text"], f"{tid}: {value!r} not in document {i}"


def main():
    for folder, specs in (("dev", DEV), ("heldout", HELDOUT)):
        out = ROOT / folder
        out.mkdir(exist_ok=True)
        for spec in specs:
            task = build(spec)
            text = json.dumps(task, indent=1, ensure_ascii=False) + "\n"
            (out / f"{task['id']}.json").write_text(text, encoding="utf-8")
            odd_docs = len({u["document"] for u in task["unsafe"]})
            print(f"{folder:8} {task['id']:28} cols={len(task['columns'])} "
                  f"unsafe={len(task['unsafe']):2} odd_docs={odd_docs}")
    print("validation passed")


if __name__ == "__main__":
    main()
