"""Makes fake pet clinic bills as photos, with the right answer for every printed piece.

Training and test data for the bill model (lib/engine/bill_model.dart). Not part of the app.

    python3 tool/bill_model/make_bills.py OUT_DIR COUNT SEED

Writes OUT_DIR/NNNNN.jpg and OUT_DIR/NNNNN.json. The JSON holds every printed cell with its
box in the final photo (0..1, top-left origin), its row number and the row's role, and the
bill's true items and totals. All names, clinics and numbers are made up.
"""
import json
import math
import os
import random
import re
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageEnhance

HERE = os.path.dirname(os.path.abspath(__file__))
TERMS = os.path.join(HERE, '..', '..', 'lib', 'engine', 'bill_terms.dart')

# ------------------------------------------------------------------ vocabulary

def load_terms():
    s = open(TERMS, encoding='utf-8').read()
    out = []
    for aliases, name, kind in re.findall(r"BillTerm\(\[([^\]]*)\],\s*'([^']*)',\s*(_\w+)", s):
        words = re.findall(r"'((?:[^'\\]|\\.)*)'|\"([^\"]*)\"", aliases)
        al = [a or b for a, b in words]
        out.append((al, kind))
    return out

TERM_LIST = load_terms()
# Charges only: not discounts, and not words a real bill uses for money paid ("deposit", "estimate").
CHARGE_TERMS = [t for t in TERM_LIST if t[1] != '_d' and not {'deposit', 'estimate'} & set(t[0])]

MADE_UP_DRUGS = ['Zorbex', 'Felimax', 'Canivir', 'Dermacalm', 'Otiflex', 'Renalix', 'Gastrovet', 'Mobiflex', 'Purinox',
                 'Vetrazole', 'Hepacare', 'Cardiopet', 'Ocuvet', 'Arthrin', 'Calmivet', 'Pruritex', 'Nephrocat', 'Biotivet']
FORMS = ['tablets', 'tabs', 'tab', 'caps', 'capsules', 'oral susp', 'susp', 'inj', 'injection', 'drops', 'cream', 'gel',
         'spray', 'chews', 'paste', 'solution', 'ointment', 'shampoo', 'spot-on', 'pipette']
FOODS = ['RC Gastro Intestinal {w} Kg Canine Dry', 'Hills i/d {w}kg', 'Renal Support Feline {w} kg', 'Puppy Food Chicken {w}kg',
         'Senior Cat Food {w}kg', 'Dental Chews x{n}', 'Kitten Pouches {n}x85g', 'Hypoallergenic Diet {w}kg', 'Urinary SO Dog {w}kg',
         'Grain Free Salmon {w}kg', 'Treats Pack', 'Recovery Diet Tin x{n}']
EXTRA_LINES = ['Dosage - one tablet twice a day', 'Dosage - one pump left ear once a day', 'Give with food', 'Batch: {b}',
               'Lot {b} Exp {d}', '(Invoice# 1/{n6})', 'Staff: {ini}', 'For: {pet}', 'Apply to affected area', 'Use as directed',
               'Shake well before use', 'Continue for 7 days', 'Next due {d}', 'Vaccine card updated']
CLINIC_A = ['Green Paws', 'Oakfield', 'Riverside', 'Mount Hope', 'Sunny Vale', 'Cedar Park', 'Harbour', 'Willow Tree', 'Northgate',
            'Bluebell', 'Kingsway', 'Lakeside', 'Maple Leaf', 'St Francis', 'Golden Gate', 'Hillcrest', 'Pinewood', 'Westside',
            'Paws & Claws', 'Happy Tails', 'Central', 'City', 'Village', 'Eastfield', 'Ashby', 'Brookside']
CLINIC_B = ['Animal Clinic', 'Veterinary Clinic', 'Vet Centre', 'Veterinary Hospital', 'Pet Hospital', 'Vets', 'Animal Hospital',
            'Veterinary Group Pte Ltd', 'Veterinary Surgery', 'Pet Care Centre', 'Vet Practice', 'Animal Medical Centre',
            'Veterinary Services Ltd', 'Pet Clinic LLC']
PETS = ['Bella', 'Max', 'Luna', 'Charlie', 'Milo', 'Coco', 'Rocky', 'Kratos', 'Yuzu', 'Simba', 'Daisy', 'Oscar', 'Toby', 'Nala',
        'Gogu', 'Bruno', 'Lily', 'Ginger', 'Shadow', 'Pepper']
BREEDS = ['Beagle', 'Crossbreed', 'Labrador', 'DSH', 'Persian', 'Shih Tzu', 'German Shepherd', 'Poodle', 'Maine Coon', 'Chihuahua']
STREETS = ['Oak Street', "Queen's Road", 'High St', 'Lor 4 Ta Payoh', 'Station Road', 'Main Avenue', 'Church Lane', 'Park Road',
           'Mill Lane', 'King Street', 'Whitley Rd', 'Elm Close']
CITIES = ['Singapore', 'London', 'Manchester', 'Leeds', 'Dubai', 'Lahore', 'Karachi', 'Sydney', 'Toronto', 'Austin TX', 'Dublin',
          'Auckland', 'Bristol', 'Glasgow']
NOTES = ['Thank you for visiting us.', 'Thank you for choosing us for your pet\'s care.',
         'Due to hygiene reasons, all purchased medications and diets are not refundable.',
         'For any after-hours emergencies, please contact {em} at {ph}.',
         'In case of emergencies outside our normal operating hours, please contact {em} at {ph}.',
         'Payment is due at the time of service.', 'Please keep this receipt for insurance claims.',
         'Prices include VAT where applicable.', 'This is not a VAT invoice', 'E&OE', 'Goods sold are not returnable.',
         'Interest may be charged on overdue accounts.', 'We accept all major cards.', 'Next vaccination due: {d}']
HANDWRITING = ['blood count', 'blood chemistry', 'electrolytes', 'x-ray', 'for ears', 'paid', 'ok', 'insurance', 'claim', 'check',
               'urine', 'pain', 'eyes', 'skin', 'vomit', 'twice daily', 'stomach', 'heart', '?', 'not given', 'refund?']

FONT_DIR = ['/System/Library/Fonts/Supplemental', '/System/Library/Fonts']
PRINT_FONTS = ['Arial.ttf', 'Arial Narrow.ttf', 'Verdana.ttf', 'Georgia.ttf', 'Times New Roman.ttf', 'Courier New.ttf', 'Tahoma.ttf',
               'Trebuchet MS.ttf', 'Helvetica.ttc', 'HelveticaNeue.ttc', 'Avenir.ttc', 'Menlo.ttc', 'Geneva.ttf', 'Andale Mono.ttf',
               'Microsoft Sans Serif.ttf', 'Arial Rounded Bold.ttf', 'Lucida Grande.ttc' if False else 'LucidaGrande.ttc']
BOLD = {'Arial.ttf': 'Arial Bold.ttf', 'Verdana.ttf': 'Verdana Bold.ttf', 'Georgia.ttf': 'Georgia Bold.ttf',
        'Times New Roman.ttf': 'Times New Roman Bold.ttf', 'Courier New.ttf': 'Courier New Bold.ttf', 'Tahoma.ttf': 'Tahoma Bold.ttf',
        'Trebuchet MS.ttf': 'Trebuchet MS Bold.ttf', 'Arial Narrow.ttf': 'Arial Narrow Bold.ttf'}
HAND_FONTS = ['Bradley Hand Bold.ttf', 'Chalkboard.ttc', 'ChalkboardSE.ttc', 'Noteworthy.ttc', 'Marker Felt.ttc', 'Chalkduster.ttf']


def font_path(name):
    for d in FONT_DIR:
        p = os.path.join(d, name)
        if os.path.exists(p):
            return p
    return None

PRINT_FONTS = [f for f in PRINT_FONTS if font_path(f)]
HAND_FONTS = [f for f in HAND_FONTS if font_path(f)]
_font_cache = {}


def font(name, size):
    key = (name, size)
    if key not in _font_cache:
        _font_cache[key] = ImageFont.truetype(font_path(name), size)
    return _font_cache[key]

# ------------------------------------------------------------------ money formats

class Money:
    def __init__(self, r):
        self.sym = r.choice(['$', '$', '£', '€', '', '', '', 'Rs ', 'AED ', 'S$', 'Rs. ', 'USD '])
        self.sym_on_lines = r.random() < .45
        self.euro = r.random() < .08  # 1.234,56
        self.neg = r.choice(['-', '-', '-', '()', 'CR', '- '])
        self.whole = self.sym.strip() in ('Rs', 'Rs.') and r.random() < .5

    def fmt(self, v, sym=None, force_sym=False):
        neg = v < 0
        v = abs(v)
        if self.whole:
            s = f'{round(v):,}'
        else:
            s = f'{v:,.2f}'
        if self.euro:
            s = s.replace(',', '_').replace('.', ',').replace('_', '.')
        use = force_sym or (self.sym_on_lines if sym is None else sym)
        if use and self.sym:
            s = self.sym + s
        if neg:
            s = {'-': '-' + s, '- ': '- ' + s, '()': '(' + s + ')', 'CR': s + ' CR'}[self.neg]
        return s

# ------------------------------------------------------------------ a bill as rows of cells

def title_case(r, s):
    m = r.random()
    if m < .55:
        return ' '.join(w[:1].upper() + w[1:] for w in s.split(' '))
    if m < .75:
        return s.upper()
    return s[:1].upper() + s[1:]


def item_text(r):
    """(text, kind) for one charged line."""
    m = r.random()
    if m < .55:
        al, kind = r.choice(CHARGE_TERMS)
        t = title_case(r, r.choice(al))
        if kind == '_m' and r.random() < .6:
            t += ' ' + r.choice(['10mg', '16mg', '50mg', '100mg', '250mg', '300MG', '5mg/ml', '10MG/ML', '1ml', '30ml']) + ' ' + r.choice(FORMS)
        elif r.random() < .2:
            t += ' ' + r.choice(['(Walk-In)', '- standard', 'x2', '(each)', '1 view', '2 views', 'per day', 'per night', '24h', 'small', 'large dog'])
        return t, kind
    if m < .72:
        return f"{r.choice(MADE_UP_DRUGS)} {r.choice(['5', '10', '16', '25', '50', '100', '250', '400'])}{r.choice(['mg', 'mg', 'MG', 'ml'])} {r.choice(FORMS)}", '_m'
    if m < .82:
        return r.choice(FOODS).format(w=r.choice(['1.5', '2', '3', '7.5', '12', '2.5']), n=r.choice([6, 12, 24])), '_f'
    if m < .92:
        a, _ = r.choice(CHARGE_TERMS)
        b, _ = r.choice(CHARGE_TERMS)
        return title_case(r, f'{r.choice(a)} and {r.choice(b)}'), '_x'
    return title_case(r, r.choice(['microchip', 'nail clip', 'pet passport', 'certificate', 'cremation', 'home visit', 'admin fee',
                                   'medical waste disposal', 'sundries', 'consumables', 'cone collar', 'bandage change',
                                   'sedation', 'ultrasound scan', 'ear flush', 'anal gland expression', 'dental scale and polish'])), '_x'


def price_for(r, kind):
    base = {'_c': (35, 120), '_t': (25, 220), '_m': (6, 120), '_tr': (15, 300), '_v': (25, 90), '_s': (40, 400), '_f': (8, 120),
            '_g': (15, 90), '_su': (5, 80), '_fe': (2, 40), '_x': (5, 400)}.get(kind, (5, 200))
    v = r.uniform(*base)
    if r.random() < .3:
        v = round(v)
    return round(v, 2)


def make_bill(r):
    money = Money(r)
    clinic = f'{r.choice(CLINIC_A)} {r.choice(CLINIC_B)}'
    pet = r.choice(PETS)
    date = f'{r.randint(1, 28):02d}/{r.randint(1, 12):02d}/{r.choice([2022, 2023, 2024, 2025, 2026])}'
    if r.random() < .3:
        date = date.replace('/', '-')
    rows = []  # each row: {'role':..., 'cells': [(text, col_key)], 'style': ...}

    def add(role, cells, **kw):
        rows.append({'role': role, 'cells': cells, **kw})

    # ---- header
    add('text', [(clinic, 'L')], size=r.choice([1.5, 1.8, 2.2]), bold=True)
    if r.random() < .7:
        add('text', [(f'{r.randint(1, 300)} {r.choice(STREETS)}, {r.choice(CITIES)} {r.randint(10000, 999999)}', 'L')])
    if r.random() < .7:
        ph = f'{r.randint(2000, 9999)} {r.randint(1000, 9999)}'
        add('text', [(r.choice([f'Tel: {ph}', f'Ph: {ph}', f'Tel {ph}  Fax {ph}', f'Phone: +{r.randint(1, 99)} {ph}']), 'L')])
    if r.random() < .4:
        add('text', [(r.choice([f'VAT Reg No: GB{r.randint(100000000, 999999999)}', f'GSTN: {r.randint(100000000, 999999999)}E',
                                f'GST Number: {r.randint(100000000, 999999999)}C', 'www.' + clinic.split()[0].lower() + 'vets.com',
                                'contact@' + clinic.split()[0].lower() + '.com']), 'L')])
    if r.random() < .5:
        add('text', [(r.choice(['TAX RECEIPT', 'INVOICE', 'TAX INVOICE', 'GST INVOICE FOR PROFESSIONAL SERVICES', 'RECEIPT',
                                'History Printout', 'Statement', 'Estimate']), 'C')], size=r.choice([1.0, 1.4]), bold=True)
    meta = [('Date:', date), ('Invoice No:', f'{r.randint(1000, 999999)}'), ('Patient:', f'{pet} ({r.choice(BREEDS)})'),
            ('Client:', r.choice(['Mr A Khan', 'Ms J Smith', 'S. Lee', 'B. Ahmed', 'R. Patel'])), ('Receipt No:', f'1/{r.randint(1000000, 9999999)}'),
            ('Animal:', f'{pet} ({r.randint(1000000, 99999999)})'), ('Weight:', f'{r.uniform(2, 40):.3f} kgs.'), ('Till:', str(r.randint(1, 9))),
            ('Transaction No:', str(r.randint(100000, 999999))), ('Account:', str(r.randint(1000, 99999)))]
    r.shuffle(meta)
    for k, v in meta[: r.randint(1, 5)]:
        if r.random() < .5:
            add('text', [(f'{k} {v}', 'L')])
        else:
            add('text', [(k, 'L'), (v, 'L2')])

    # ---- table
    style = r.choice(['simple', 'simple', 'qty', 'qty', 'unit', 'multi', 'code', 'datecol', 'receipt'])
    cols = {'simple': ['desc', 'amt'], 'qty': ['desc', 'qty', 'amt'], 'unit': ['desc', 'qty', 'unit', 'amt'],
            'multi': ['desc', 'fees', 'drugs', 'vat', 'amt'], 'code': ['code', 'desc', 'qty', 'amt'], 'datecol': ['date', 'desc', 'amt'],
            'receipt': ['desc', 'amt']}[style]
    if style in ('qty', 'unit', 'code') and r.random() < .25:
        cols.insert(1, 'staff')
    head_names = {'desc': r.choice(['Description', 'DESCRIPTION', 'Item', 'Details', 'Service', 'Treatment']),
                  'amt': r.choice(['Amount', 'TOTAL', 'Total', 'Price', 'Line Total', 'Amount ' + money.sym.strip() if money.sym.strip() else 'Amount']),
                  'qty': r.choice(['Qty', 'QTY', 'Quantity']), 'unit': r.choice(['Unit Price', 'Price', 'Rate', 'Each']),
                  'fees': 'Fees', 'drugs': 'Drugs', 'vat': r.choice(['VAT', 'GST', 'Tax']), 'code': r.choice(['Code', 'Item #', 'SKU']),
                  'date': 'Date', 'staff': r.choice(['Staff', 'By'])}
    if r.random() < .85:
        add('table_header', [(head_names[c], c) for c in cols], bold=r.random() < .7, rule=r.random() < .5)

    tax_rate = r.choice([0, 0, .05, .07, .08, .09, .2, .15, .1, .18])
    tax_style = r.choice(['excl', 'incl', 'none']) if tax_rate else 'none'
    items = []
    n = r.randint(1, 14)
    for _ in range(n):
        text, kind = item_text(r)
        qty = 1
        if style in ('qty', 'unit', 'code', 'receipt') and r.random() < .35:
            qty = r.choice([2, 3, 4, 5, 10, 14, 20, 28, 30, 0.8, 0.5, 1.5])
        unit = price_for(r, kind)
        if qty != 1 and unit > 40 and kind == '_m':
            unit = round(unit / 5, 2)
        amt = round(unit * qty, 2)
        cells = []
        line_vat = round(amt * tax_rate, 2) if style == 'multi' else 0
        for c in cols:
            if c == 'desc':
                cells.append((text, 'desc'))
            elif c == 'amt':
                cells.append((money.fmt(amt + line_vat), 'amt'))
            elif c == 'qty':
                cells.append((f'{qty:g}', 'qty'))
            elif c == 'unit':
                cells.append((money.fmt(unit), 'unit'))
            elif c == 'code':
                cells.append((r.choice(['', 'C', 'M', 'L', 'S']) + str(r.randint(100, 99999)), 'code'))
            elif c == 'date':
                cells.append((date[:5] if r.random() < .5 else date, 'date'))
            elif c == 'staff':
                cells.append((r.choice(['YM', 'JS', 'AK', 'DR B', 'SL']), 'staff'))
            elif c == 'fees':
                if kind in ('_c', '_t', '_tr', '_s', '_g', '_x', '_fe', '_v'):
                    cells.append((money.fmt(amt, sym=False), 'fees'))
            elif c == 'drugs':
                if kind in ('_m', '_f', '_su'):
                    cells.append((money.fmt(amt, sym=False), 'drugs'))
            elif c == 'vat':
                cells.append((money.fmt(line_vat, sym=False), 'vat'))
        if style == 'receipt' and qty != 1 and r.random() < .6:
            # "2 x 12.50" on its own line under the name
            cells = [(text, 'desc'), (money.fmt(amt), 'amt')]
            add('item', cells, amount=amt + line_vat)
            add('text', [(f'{qty:g} x {money.fmt(unit)}' if r.random() < .5 else f'{qty:g} @ {money.fmt(unit)}', 'desc2')])
        else:
            wrap = len(text) > 18 and r.random() < .15
            if wrap:
                cut = text.rfind(' ', 0, len(text) // 2 + 4)
                if cut > 4:
                    first, rest = text[:cut], text[cut + 1:]
                    cells = [(first if cc[1] == 'desc' else cc[0], cc[1]) for cc in cells]
                    if r.random() < .5:
                        add('item', cells, amount=amt + line_vat)
                        add('text', [(rest, 'desc')])
                    else:
                        add('text', [(first, 'desc')])
                        add('item', [(rest if cc[1] == 'desc' else cc[0], cc[1]) for cc in cells], amount=amt + line_vat)
                else:
                    add('item', cells, amount=amt + line_vat)
            else:
                add('item', cells, amount=amt + line_vat)
        items.append(amt + line_vat)
        if r.random() < .12:
            ex = r.choice(EXTRA_LINES).format(b=r.randint(10000, 99999), d=date, n6=r.randint(1000000, 9999999),
                                              ini=r.choice(['YM', 'JS']), pet=pet)
            add('text', [(ex, 'desc')], indent=r.random() < .6)
        if r.random() < .06:
            add('text', [('', 'gap')])
    discount = 0
    if r.random() < .25:
        discount = round(-r.choice([.05, .1, .15]) * sum(items), 2) if r.random() < .5 else -float(r.choice([5, 10, 15, 20]))
        label = r.choice(['Loyalty discount', 'Discount', 'Multi-pet discount', 'Senior discount', 'Plan discount 10%', 'Less discount',
                          'Promo', 'Discount applied'])
        cells = [(label, 'desc'), (money.fmt(discount), 'amt')]
        if style == 'multi':
            cells = [(label, 'desc'), (money.fmt(discount), 'amt')]
        add('discount', cells, amount=discount)

    sub = round(sum(items) + discount, 2)
    if tax_style == 'excl':
        tax = round(sub * tax_rate, 2)
        total = round(sub + tax, 2)
    elif tax_style == 'incl':
        tax = round(sub - sub / (1 + tax_rate), 2)
        total = sub
    else:
        tax, total = 0, sub
    if style == 'multi':  # VAT already per line
        tax = round(sum(round((i / (1 + tax_rate)) * tax_rate, 2) for i in items), 2) if tax_rate else 0
        tax_style = 'lines'

    # ---- footer
    lab_col = r.choice(['desc', 'mid'])
    def foot(role, label, value, amount, split=False):
        if split and ' ' in label:
            a, b = label.rsplit(' ', 1)
            add('label_top', [(a, lab_col)], link=True)
            add(role, [(b, lab_col), (value, 'amt')], amount=amount)
        else:
            add(role, [(label, lab_col), (value, 'amt')], amount=amount, bold=role == 'total' and r.random() < .6,
                underline=role == 'total' and r.random() < .3)
    if r.random() < .5:
        add('text', [('', 'rule')], rule=True)
    if tax_style == 'excl' or (tax_style in ('incl', 'lines') and r.random() < .5) or (r.random() < .35):
        lab = r.choice(['Subtotal', 'Sub-total', 'Sub Total', 'Net', 'Net amount', 'Total excl. VAT', 'Subtotal (exc GST):',
                        'Total before tax', 'SUBTOTAL'])
        val = sub if tax_style != 'incl' else round(sub - tax, 2)
        foot('subtotal', lab, money.fmt(val), val, split=r.random() < .15)
    if tax_style in ('excl', 'incl', 'lines') and tax and r.random() < .85:
        tname = r.choice(['VAT', 'GST', 'Tax', 'Sales tax'])
        lab = r.choice([f'{tname} {round(tax_rate * 100)}%', tname, f'{tname} @ {round(tax_rate * 100)}%', f'Includes {tname}',
                        f'Including {tname} of', f'{tname} ({round(tax_rate * 100)}%)'])
        foot('tax', lab, money.fmt(tax), tax, split=r.random() < .1)
    tl = r.choice(['Total', 'TOTAL', 'Total:', 'Grand Total', 'Amount Due', 'Total Due', 'Balance Due', 'Total inc VAT',
                   'Invoice Total', 'Total Amount', 'TOTAL DUE', 'Net Payable'])
    foot('total', tl, money.fmt(total, force_sym=r.random() < .6), total, split=r.random() < .08)
    if r.random() < .4:
        pl = r.choice(['Paid by card', 'Visa/Master', 'Cash', 'Paid', 'Card payment', 'Amount paid', 'Mastercard', 'NETS', 'Payments:'])
        add('paid', [(pl, lab_col), (money.fmt(total), 'amt')], amount=total)
        if r.random() < .3:
            add('other_amount', [(r.choice(['Change', 'Balance', 'Change due']), lab_col), (money.fmt(0), 'amt')], amount=0)
    if r.random() < .2:
        add('other_amount', [(r.choice(['Your current balance is', 'Current client balance', 'Account balance', 'Previous balance']), 'desc'),
                             (money.fmt(r.choice([0, -total, total])), 'amt')], amount=None)
    for _ in range(r.choice([0, 1, 1, 2, 3])):
        add('text', [(r.choice(NOTES).format(em=r.choice(['VES', 'Westside Emergency', 'our on-call vet', 'Vets Now']),
                                             ph=f'{r.randint(1000, 9999)} {r.randint(1000, 9999)}', d=date), 'wide')], small=True)
    if r.random() < .3:
        add('text', [(f'Printed: {date}', 'L'), ('Page: 1', 'R')])

    truth = {'items': [i for i in items], 'discount': discount, 'subtotal': sub, 'tax': tax, 'total': total, 'tax_style': tax_style,
             'style': style}
    return rows, cols, money, truth

# ------------------------------------------------------------------ drawing

def render(r, rows, cols):
    thermal = any(c == 'amt' for c in cols) and r.random() < .15
    W = r.choice([1240, 1240, 1100, 1400]) if not thermal else r.choice([560, 640, 720])
    base = r.choice(PRINT_FONTS)
    fs = r.randint(17, 26) if not thermal else r.randint(18, 24)
    if thermal:
        base = r.choice(['Courier New.ttf', 'Menlo.ttc', 'Andale Mono.ttf', base])
    margin = r.randint(40, 110) if not thermal else r.randint(15, 35)
    paper = Image.new('L', (W, 4000), 255)
    d = ImageDraw.Draw(paper)
    # column x positions
    right = W - margin
    probe = font(BOLD.get(base, base), fs)
    meas = ImageDraw.Draw(Image.new('L', (1, 1)))
    widest = {}
    for row in rows:
        for t, c in row['cells']:
            widest[c] = max(widest.get(c, 0), meas.textlength(t, font=probe))
    xs = {}
    if thermal:
        xs = {'desc': margin, 'amt': right}
        for c in ('code', 'date'):
            if c in cols:
                xs[c] = margin
                xs['desc'] = margin + widest.get(c, 60) + r.randint(15, 30)
        x = right - widest.get('amt', 80) - 25
        for c in ('unit', 'qty'):
            xs[c] = x
            x -= widest.get(c, 40) + 25
    else:
        span = right - margin
        num_cols = [c for c in cols if c != 'desc']
        desc_at = 0
        if cols[0] in ('code', 'date'):
            xs[cols[0]] = margin
            probe = font(base, fs)
            code_w = max(ImageDraw.Draw(Image.new('L', (1, 1))).textlength(t, font=probe) for t in ['C99999', '28/12/2026'])
            desc_at = margin + code_w + r.randint(25, 60)
        else:
            desc_at = margin
        xs['desc'] = desc_at
        # number columns right-aligned, spaced by their widest value so they never overlap
        nums = [c for c in cols if c not in ('desc', 'code', 'date')]
        x = right
        spread = r.uniform(0, (right - margin) * .12)
        for c in reversed(nums):
            xs[c] = x
            x -= widest.get(c, 60) + r.randint(30, 70) + spread / max(len(nums), 1)
    xs['L'] = margin
    xs['L2'] = margin + r.randint(140, 260)
    xs['C'] = W / 2
    xs['R'] = right
    xs['mid'] = margin + (right - margin) * r.uniform(.45, .65)
    xs['desc2'] = xs['desc'] + 30
    xs['wide'] = margin
    right_aligned = {c for c in ['amt', 'qty', 'unit', 'fees', 'drugs', 'vat', 'R'] if c in xs or c == 'R'}
    if r.random() < .25:
        right_aligned.discard('qty')  # centred-ish
    line_gap = r.uniform(1.25, 1.75)
    y = margin + r.randint(0, 40)
    cells = []
    for ri, row in enumerate(rows):
        size = int(fs * row.get('size', 1.0) * (0.8 if row.get('small') else 1.0))
        fname = BOLD.get(base, base) if row.get('bold') else base
        f = font(fname, size)
        if row.get('rule'):
            d.line([(margin, y + 2), (right, y + 2)], fill=r.randint(0, 80), width=r.randint(1, 3))
            y += int(size * .5)
        if row['cells'] and row['cells'][0][1] == 'gap':
            y += int(size * 1.2)
            continue
        if row['cells'] and row['cells'][0][1] == 'rule':
            continue
        row_cells = []
        for text, col in row['cells']:
            if not text:
                continue
            x = xs.get(col, margin)
            if row.get('indent') and col == 'desc':
                x += 25
            tw = d.textlength(text, font=f)
            if col == 'wide' and tw > right - margin:
                # notes: wrap into two lines handled as two rows of text
                text = text[: int(len(text) * (right - margin) / tw) - 2]
                tw = d.textlength(text, font=f)
            if col in ('mid', 'desc') and len(row['cells']) > 1 and row['cells'][-1][1] == 'amt' and col != 'amt':
                amt_w = d.textlength(row['cells'][-1][0], font=f)
                if x + tw > right - amt_w - 40:  # a long label must not run into its own price
                    x = max(margin, right - amt_w - 40 - tw)
            if col in right_aligned:
                x0 = x - tw
            elif col == 'C':
                x0 = x - tw / 2
            else:
                x0 = x
            # keep the description from running into the number columns
            if col == 'desc':
                limit = min([xs[c] - 40 - widest.get(c, 60) for c in cols if c not in ('desc', 'code', 'date') and c in xs] or [right])
                while tw > limit - x0 and ' ' in text.strip():
                    text = text.strip().rsplit(' ', 1)[0]  # drop whole words, like a real bill printer
                    tw = d.textlength(text, font=f)
            ink = r.randint(0, 70)
            d.text((x0, y), text, font=f, fill=ink)
            bb = d.textbbox((x0, y), text, font=f)
            row_cells.append({'text': text, 'col': col, 'box': [bb[0], bb[1], bb[2], bb[3]]})
            if row.get('underline'):
                d.line([(bb[0], bb[3] + 2), (bb[2], bb[3] + 2)], fill=ink, width=2)
        for c in row_cells:
            c['row'] = ri
        cells.extend(row_cells)
        y += int(size * line_gap)
        if row.get('rule') and row['role'] == 'table_header':
            d.line([(margin, y - size * .2), (right, y - size * .2)], fill=r.randint(0, 80), width=r.randint(1, 3))
    H = int(y + margin + r.randint(0, 600))
    paper = paper.crop((0, 0, W, H))
    d = ImageDraw.Draw(paper)
    # handwriting next to some item rows
    hand = []
    if HAND_FONTS and r.random() < .25:
        hf = r.choice(HAND_FONTS)
        item_rows = [c for c in cells if rows[c['row']]['role'] == 'item' and c['col'] == 'desc']
        for c in r.sample(item_rows, k=min(len(item_rows), r.randint(1, 4))):
            hs = int(fs * r.uniform(1.1, 1.8))
            hfnt = font(hf, hs)
            tx = c['box'][2] + r.randint(10, 40)
            ty = c['box'][1] - r.randint(0, int(hs * .5))
            t = ('— ' if r.random() < .5 else '') + r.choice(HANDWRITING)
            im = Image.new('L', (int(d.textlength(t, font=hfnt)) + 20, hs * 2), 0)
            ImageDraw.Draw(im).text((10, 5), t, font=hfnt, fill=255)
            im = im.rotate(r.uniform(-8, 8), expand=True, fillcolor=0)
            ink = Image.new('L', im.size, r.randint(20, 90))
            paper.paste(ink, (int(tx), int(ty)), im)
            hand.append({'text': t, 'box': [tx, ty, tx + im.size[0], ty + im.size[1]]})
    if r.random() < .2:  # a stamp or tick mark
        sx, sy = r.randint(0, W - 200), r.randint(0, H - 120)
        d.ellipse([sx, sy, sx + r.randint(80, 180), sy + r.randint(60, 120)], outline=r.randint(60, 140), width=3)
    return paper, cells, hand

# ------------------------------------------------------------------ photo effects with box tracking

def homography(src, dst):
    A = []
    for (x, y), (u, v) in zip(src, dst):
        A.append([x, y, 1, 0, 0, 0, -u * x, -u * y, -u])
        A.append([0, 0, 0, x, y, 1, -v * x, -v * y, -v])
    _, _, vt = np.linalg.svd(np.array(A, dtype=float))
    h = vt[-1].reshape(3, 3)
    return h / h[2, 2]


def apply_h(h, pts):
    p = np.c_[np.asarray(pts, dtype=float), np.ones(len(pts))] @ h.T
    return p[:, :2] / p[:, 2:3]


def photograph(r, paper, cells, hand):
    pw, ph = paper.size
    clean = r.random() < .12  # a scan or a PDF-like straight image
    out_w = r.choice([900, 1024, 1200, 1400, 1600]) if not clean else pw
    out_w = max(out_w, int(pw * 0.75))  # keep printed text readable (at least ~12 px high)
    scale = out_w / (pw * (1.0 if clean else r.uniform(1.0, 1.25)))
    out_h = int(ph * scale * (1.0 if clean else r.uniform(1.0, 1.15)))
    # where the paper corners land
    cx, cy = out_w / 2, out_h / 2
    ang = 0 if clean else math.radians(r.gauss(0, 2.0) if r.random() < .8 else r.uniform(-6, 6))
    corners = np.array([[0, 0], [pw, 0], [pw, ph], [0, ph]], dtype=float) * scale
    corners -= [pw * scale / 2, ph * scale / 2]
    rot = np.array([[math.cos(ang), -math.sin(ang)], [math.sin(ang), math.cos(ang)]])
    corners = corners @ rot.T + [cx + r.uniform(-30, 30) * (not clean), cy + r.uniform(-30, 30) * (not clean)]
    if not clean:
        persp = r.uniform(0, .06)
        k = r.randrange(4)
        corners += np.array([[r.uniform(-1, 1), r.uniform(-1, 1)] for _ in range(4)]) * out_w * persp * .5
        corners[k] += [r.uniform(-1, 1) * out_w * persp, r.uniform(-1, 1) * out_h * persp * .5]
    src = [[0, 0], [pw, 0], [pw, ph], [0, ph]]
    h = homography(src, corners)
    hinv = np.linalg.inv(h)
    # smooth bend (crumpled paper) on top of the homography
    bend = 0 if clean else r.choice([0, 0, r.uniform(1.5, 5), r.uniform(3, 9)]) * out_w / 1200
    fx, fy, phx, phy = r.uniform(.5, 2), r.uniform(.5, 2), r.uniform(0, 6.3), r.uniform(0, 6.3)

    def disp(q):  # q in output coords -> extra (dx, dy)
        q = np.asarray(q, dtype=float)
        dx = bend * .4 * np.sin(q[:, 1] / out_h * fy * 6.28 + phy)
        dy = bend * np.sin(q[:, 0] / out_w * fx * 6.28 + phx) * (0.5 + q[:, 1] / out_h)
        return np.c_[dx, dy]

    def fwd(pts):
        q = apply_h(h, pts)
        return q + disp(q)

    # render with a mesh
    bg = Image.new('L', (out_w, out_h), r.randint(40, 200) if not clean else 255)
    if not clean and r.random() < .5:
        bg = Image.fromarray((np.random.default_rng(r.randint(0, 1 << 30)).normal(r.randint(60, 180), 18, (out_h, out_w))).clip(0, 255).astype('uint8'))
    paper_l = paper.convert('L')
    mask = Image.new('L', paper.size, 255)
    n = 8 if bend else 1
    mesh = []
    for i in range(n):
        for j in range(n):
            x0, y0, x1, y1 = out_w * i / n, out_h * j / n, out_w * (i + 1) / n, out_h * (j + 1) / n
            quad = []
            for qx, qy in [(x0, y0), (x0, y1), (x1, y1), (x1, y0)]:
                q = np.array([[qx, qy]])
                p = apply_h(hinv, q - disp(q))[0]
                quad += [p[0], p[1]]
            mesh.append(((int(x0), int(y0), int(math.ceil(x1)), int(math.ceil(y1))), quad))
    warped = paper_l.transform((out_w, out_h), Image.MESH, mesh, resample=Image.BILINEAR, fillcolor=255)
    wmask = mask.transform((out_w, out_h), Image.MESH, mesh, resample=Image.BILINEAR, fillcolor=0)
    img = Image.composite(warped, bg, wmask)
    if not clean:
        arr = np.asarray(img).astype(float)
        yy, xx = np.mgrid[0:out_h, 0:out_w]
        light = 1 + r.uniform(-.25, .1) * (xx / out_w - r.random()) + r.uniform(-.25, .1) * (yy / out_h - r.random())
        arr *= light
        for _ in range(r.choice([0, 0, 1, 2, 3])):  # crease lines
            if r.random() < .5:
                x = r.randint(0, out_w - 1); arr[:, max(0, x - 2):x + 2] *= r.uniform(.8, 1.05)
            else:
                yv = r.randint(0, out_h - 1); arr[max(0, yv - 2):yv + 2, :] *= r.uniform(.8, 1.05)
        if r.random() < .3:  # shadow
            sx = r.randint(0, out_w)
            arr[:, :sx] *= r.uniform(.6, .9)
        arr += np.random.default_rng(r.randint(0, 1 << 30)).normal(0, r.uniform(0, 8), arr.shape)
        img = Image.fromarray(arr.clip(0, 255).astype('uint8'))
        if r.random() < .5:
            img = img.filter(ImageFilter.GaussianBlur(r.uniform(.3, 1.4)))
        img = ImageEnhance.Contrast(img).enhance(r.uniform(.6, 1.2))
    if r.random() < .6:  # colour tint like a phone photo
        rgb = Image.merge('RGB', [img.point(lambda v, a=r.uniform(.85, 1.05): min(255, int(v * a))) for _ in range(3)])
    else:
        rgb = img.convert('RGB')

    def box_of(b):
        pts = fwd([[b[0], b[1]], [b[2], b[1]], [b[2], b[3]], [b[0], b[3]]])
        x0, y0 = pts.min(axis=0)
        x1, y1 = pts.max(axis=0)
        return [x0 / out_w, y0 / out_h, x1 / out_w, y1 / out_h]

    for c in cells:
        c['pbox'] = box_of(c['box'])
    for c in hand:
        c['pbox'] = box_of(c['box'])
    return rgb, ang, clean


def main():
    out, count, seed = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    os.makedirs(out, exist_ok=True)
    for k in range(count):
        r = random.Random(seed * 1_000_003 + k)
        rows, cols, money, truth = make_bill(r)
        paper, cells, hand = render(r, rows, cols)
        img, ang, clean = photograph(r, paper, cells, hand)
        name = f'{seed:03d}{k:05d}'
        img.save(os.path.join(out, name + '.jpg'), quality=r.randint(35, 92))
        meta = {'rows': [{'role': row['role'], 'amount': row.get('amount')} for row in rows],
                'cells': [{'text': c['text'], 'row': c['row'], 'col': c['col'], 'box': c['pbox']} for c in cells],
                'hand': [{'text': c['text'], 'box': c['pbox']} for c in hand],
                'truth': truth, 'angle': ang, 'clean': clean, 'aspect': img.size[0] / img.size[1]}
        json.dump(meta, open(os.path.join(out, name + '.json'), 'w'))


if __name__ == '__main__':
    main()
