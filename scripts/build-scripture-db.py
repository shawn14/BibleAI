#!/usr/bin/env python3
"""Build BibleAI/Resources/Scripture.db from openly licensed sources.

Usage: build-scripture-db.py <folder of source checkouts> <output.db>

| Folder                   | Repository (pinned commit below)       | Used for                    | License          |
| open-bibles              | seven1m/open-bibles                    | KJV, WEB, BSB text          | public domain    |
| morphhb                  | openscriptures/morphhb                 | Hebrew words in each verse  | CC BY 4.0        |
| byzantine-majority-text  | byztxt/byzantine-majority-text         | Greek words in each verse   | public domain    |
| HebrewLexicon            | openscriptures/HebrewLexicon           | Hebrew Strong's entries     | CC BY 4.0        |
| strongs-dictionary-xml   | morphgnt/strongs-dictionary-xml        | Greek Strong's entries      | CC0              |
| bible_databases          | scrollmapper/bible_databases (OpenBible.info data) | cross references | CC BY         |
| bible_databases          | scrollmapper/bible_databases KJV, KJVPCE | checking the KJV text     | public domain    |
| Bible-kjv                | aruljohn/Bible-kjv                     | checking the KJV text       | public domain    |

open-bibles is the text that bible-api.com, the app's earlier provider, serves.
Every verse is copied as published, apart from line-break spaces and the copying errors described in
correct_kjv. Nothing here writes or paraphrases Scripture.
"""
import collections
import csv
import difflib
import json
import pathlib
import re
import sqlite3
import subprocess
import sys
import xml.etree.ElementTree as ET

PINS = {
    'open-bibles': '3c3298f0e12b14f279c3080851e07745d8403d0a', 'morphhb': 'db6c5c9b46b8f39346f10915ddb1a70dcd429901', 'byzantine-majority-text': 'ec71074459e13b7ef9c3831fcc804d5e364f2dfc',
    'HebrewLexicon': '21c9add13bc727d3a951361778e97e3ff7afd1ce', 'strongs-dictionary-xml': 'dd6758b82f46b620804a8ea677d715844679eea1', 'bible_databases': '59b18c5af5845728c275d5b7178ad0d024172b1f',
    'Bible-kjv': 'a9aa4e55afbb3e095f57e4b14cd1f22c5ee8d7c9',
}
# OSIS code, USFX code, Byzantine file name, chapters. Order matches BibleBookInfo.allBooks.
BOOKS = [row.split() for row in '''
Gen GEN - 50|Exod EXO - 40|Lev LEV - 27|Num NUM - 36|Deut DEU - 34|Josh JOS - 24|Judg JDG - 21|Ruth RUT - 4
1Sam 1SA - 31|2Sam 2SA - 24|1Kgs 1KI - 22|2Kgs 2KI - 25|1Chr 1CH - 29|2Chr 2CH - 36|Ezra EZR - 10|Neh NEH - 13
Esth EST - 10|Job JOB - 42|Ps PSA - 150|Prov PRO - 31|Eccl ECC - 12|Song SNG - 8|Isa ISA - 66|Jer JER - 52
Lam LAM - 5|Ezek EZK - 48|Dan DAN - 12|Hos HOS - 14|Joel JOL - 3|Amos AMO - 9|Obad OBA - 1|Jonah JON - 4
Mic MIC - 7|Nah NAM - 3|Hab HAB - 3|Zeph ZEP - 3|Hag HAG - 2|Zech ZEC - 14|Mal MAL - 4
Matt MAT MAT 28|Mark MRK MAR 16|Luke LUK LUK 24|John JHN JOH 21|Acts ACT ACT 28|Rom ROM ROM 16|1Cor 1CO 1CO 16
2Cor 2CO 2CO 13|Gal GAL GAL 6|Eph EPH EPH 6|Phil PHP PHP 4|Col COL COL 4|1Thess 1TH 1TH 5|2Thess 2TH 2TH 3
1Tim 1TI 1TI 6|2Tim 2TI 2TI 4|Titus TIT TIT 3|Phlm PHM PHM 1|Heb HEB HEB 13|Jas JAS JAM 5|1Pet 1PE 1PE 5
2Pet 2PE 2PE 3|1John 1JN 1JO 5|2John 2JN 2JO 1|3John 3JN 3JO 1|Jude JUD JUD 1|Rev REV REV 22
'''.strip().replace('\n', '|').split('|')]
OSIS = {b[0]: i + 1 for i, b in enumerate(BOOKS)}
USFX = {b[1]: i + 1 for i, b in enumerate(BOOKS)}
REFERENCES_PER_VERSE = 8


def key(book, chapter, verse):
    return book * 1_000_000 + chapter * 1_000 + verse


def osis_key(ref):
    book, chapter, verse = ref.split('.')
    return key(OSIS[book], int(chapter), int(verse)) if book in OSIS else None


def squash(text):
    return ' '.join(text.split())


def local(node):
    return node.tag.rsplit('}', 1)[-1] if isinstance(node.tag, str) else ''


def read_osis(path):
    """OSIS with verse milestones. Notes and headings are not verse text."""
    verses, state = collections.OrderedDict(), {'at': None}

    def add(text):
        if state['at'] and text:
            verses[state['at']] = verses.get(state['at'], '') + text

    def walk(node):
        name = local(node)
        if name == 'verse':
            if node.get('sID'):
                state['at'] = osis_key(node.get('osisID').split()[0])
            elif node.get('eID'):
                state['at'] = None
        elif name not in ('note', 'title', 'header'):
            add(node.text)
            for child in node:
                walk(child)
        add(node.tail)

    walk(ET.parse(path).getroot())
    return {k: squash(v) for k, v in verses.items() if squash(v)}


def read_usfx(path):
    """USFX. <v> opens a verse, <ve> closes it. Footnotes, cross references and headings are skipped."""
    verses, state = {}, {'at': None, 'book': None, 'chapter': None}
    headings = {'s', 'd', 'mt', 'ms', 'r', 'sr', 'mr', 'sp', 'qa', 'cl', 'cp', 'is', 'ip'}

    def add(text):
        if state['at'] and text:
            verses[state['at']] = verses.get(state['at'], '') + text

    def walk(node):
        name = local(node)
        if name == 'book':
            state.update(book=USFX.get(node.get('id')), chapter=None, at=None)
        elif name == 'c':
            state.update(chapter=int(node.get('id')), at=None)
        elif name == 'v':
            ids = re.match(r'\d+', node.get('id'))
            state['at'] = key(state['book'], state['chapter'], int(ids[0])) if state['book'] else None
        elif name == 've':
            state['at'] = None
        style = (node.get('sfm') or node.get('style') or '').rstrip('0123456789')
        # The Berean text opens Zechariah 12:1 inside a heading, so a heading that starts a verse is read.
        opens_verse = name in ('s', 'd') and any(local(child) == 'v' for child in node)
        if opens_verse or (name not in ('f', 'x', 'fig', 's', 'd', 'h', 'toc', 'id', 'rem', 'v', 've', 'c')
                           and style not in headings):
            add(node.text)
            for child in node:
                walk(child)
        add(' ' if name in ('p', 'q', 'b') else '')
        add(node.tail)

    walk(ET.parse(path).getroot())
    return {k: squash(v) for k, v in verses.items() if squash(v)}


def read_json(path):
    books = json.loads(path.read_text(encoding='utf-8'))['books'][:66]
    return {key(number, chapter['chapter'], verse['verse']): squash(verse['text'])
            for number, book in enumerate(books, start=1) for chapter in book['chapters'] for verse in chapter['verses']}


def letters(text):
    return re.sub(r"[^a-z]", '', text.lower().replace('æ', 'ae'))


def read_chapters(folder):
    """One JSON file per book, as in Bible-kjv."""
    names = json.loads((folder / 'Books.json').read_text(encoding='utf-8'))
    books = [json.loads((folder / f"{name.replace(' ', '')}.json").read_text(encoding='utf-8')) for name in names]
    return {key(number, int(chapter['chapter']), int(verse['verse'])): squash(verse['text'])
            for number, book in enumerate(books, start=1) for chapter in book['chapters'] for verse in chapter['verses']}


def correct_kjv(kjv, copies):
    """Repair copying errors in the KJV file, such as a repeated clause in Ezekiel 17:24.

    Only a verse whose wording is found in none of three other published copies, while all three agree with
    each other, takes their text. Capitals such as LORD are kept from the KJV file, because two of those copies lack them.
    """
    fixed = {}
    for verse, text in kjv.items():
        others = {letters(copy[verse]) for copy in copies}
        if letters(text) in others:
            continue
        assert len(others) == 1, f'{verse}: the other copies disagree too'
        ours, theirs = text.split(), copies[0][verse].split()
        matcher = difflib.SequenceMatcher(None, [letters(w) for w in ours], [letters(w) for w in theirs], False)
        for a, c, size in matcher.get_matching_blocks():
            for offset in range(size):
                capitals = iter(re.sub(r'[^A-Za-z]', '', ours[a + offset]))
                theirs[c + offset] = re.sub(r'[A-Za-z]', lambda _: next(capitals), theirs[c + offset])
        fixed[verse] = ' '.join(theirs).replace('–', '-')
        assert letters(fixed[verse]) in others
    return fixed


# Capitals the rule above can't see, because it compares letters only. LORD and GOD in capitals stand for the
# Hebrew name of God. In each verse the Hebrew source and the Bible-kjv copy both contradict the KJV file.
# Other differences in capitals are left alone: the copies disagree with each other too often to follow.
CAPITALS = {
    '1Chr.9.20': ('the Lord was', 'the LORD was'), '1Chr.9.23': ('of the Lord,', 'of the LORD,'),
    'Ps.7.1': ('O Lord my God', 'O LORD my God'), 'Ps.68.20': ('unto God the Lord', 'unto GOD the Lord'),
    'Ps.106.48': ('the Lord God', 'the LORD God'), 'Isa.3.15': ('the LORD GOD', 'the Lord GOD'),
}


def correct_capitals(kjv, copy):
    fixed = {}
    for reference, (wrong, right) in CAPITALS.items():
        verse = osis_key(reference)
        assert kjv[verse].count(wrong) == 1 and right in copy[verse], reference
        fixed[verse] = kjv[verse].replace(wrong, right)
    return fixed


def tidy(text):
    """Close the gaps left where a source breaks a line inside a verse. Letters are never changed."""
    result = re.sub(r'\s*—\s*', '—', text)
    result = re.sub(r'\s+([,.;:?!)])', r'\1', result)
    result = re.sub(r'([(“‘])\s+', r'\1', result)
    result = re.sub(r'\s+([”])', r'\1', result)
    result = re.sub(r'([,;:?!])(?=[A-Za-z])', r'\1 ', result)
    assert letters(result) == letters(text)
    return result


def read_hebrew(folder):
    """Strong's numbers for each English verse, using the project's own Hebrew-to-KJV verse map.

    A Hebrew verse that only partly matches an English verse is left out instead of guessed.
    """
    full, partial = {}, set()
    for row in ET.parse(folder / 'VerseMap.xml').getroot().iter():
        if local(row) == 'verse':
            wlc, kjv = row.get('wlc'), row.get('kjv')
            if row.get('type') == 'full':
                full[osis_key(wlc)] = osis_key(kjv)
            else:
                partial.update(osis_key(ref.split('!')[0]) for ref in (wlc, kjv))
    taken = set(full.values())
    words = {}
    for book in (b[0] for b in BOOKS[:39]):
        for verse in ET.parse(folder / f'{book}.xml').getroot().iter():
            if local(verse) != 'verse':
                continue
            source = osis_key(verse.get('osisID'))
            target = full.get(source)
            if target is None:
                if source in taken or source in partial:
                    continue  # A psalm title, or a verse split differently in English.
                target = source
            if target in partial:
                continue
            found = []
            for word in verse:
                if local(word) != 'w':
                    continue
                for part in word.get('lemma').split('/'):
                    number = re.match(r'\s*(\d+)', part)
                    if number:
                        found.append('H' + number[1])
            words[target] = found  # Psalm titles map to verse 1 before the verse itself.
    return words


def read_greek(folder):
    words = {}
    for index, book in enumerate(BOOKS[39:], start=40):
        with open(folder / f'{book[2]}.csv', encoding='utf-8') as source:
            for row in csv.DictReader(source):
                words[key(index, int(row['chapter']), int(row['verse']))] = [
                    'G' + number for number in re.findall(r'(?<=\s)(\d{1,4})(?=\s|$)', row['text'])]
    return words


def read_lexicon(root):
    entries = {}
    text = lambda node: squash(''.join(node.itertext())) if node is not None else ''
    for entry in ET.parse(root / 'HebrewLexicon/HebrewStrong.xml').getroot().iter():
        if local(entry) != 'entry':
            continue
        child = {local(node): node for node in reversed(list(entry))}
        word = child['w']
        entries[entry.get('id')] = (word.text, word.get('xlit') or '', word.get('pron') or '',
                                    text(child.get('meaning')), text(child.get('usage')))

    def greek(node):
        parts = [node.text or '']
        for child in node:
            name = local(child)
            if name == 'greek':
                parts.append(child.get('unicode'))
            elif name == 'strongsref':
                parts.append(f"{child.get('language')[0]}{int(child.get('strongs'))}")
            elif name != 'pronunciation':
                parts.append(greek(child))
            parts.append(child.tail or '')
        return ''.join(parts)

    for entry in ET.parse(root / 'strongs-dictionary-xml/strongsgreek.xml').getroot().iter('entry'):
        word = entry.find('greek')
        if word is None:
            continue
        said = entry.find('pronunciation')
        read = lambda name: squash(greek(entry.find(name))) if entry.find(name) is not None else ''
        entries[f"G{int(entry.get('strongs'))}"] = (
            word.get('unicode'), word.get('translit'), said.get('strongs') if said is not None else '',
            read('strongs_def') or read('strongs_derivation'), read('kjv_def').lstrip(':-').strip())
    return entries


def read_references(path, known):
    found = collections.defaultdict(list)
    with open(path, encoding='utf-8') as source:
        next(source)
        for line in source:
            start, target, votes = line.rstrip('\n').split('\t')[:3]
            first, _, last = target.partition('-')
            origin, begin, end = osis_key(start), osis_key(first), osis_key(last) if last else None
            if int(votes) > 0 and origin in known and begin in known:
                found[origin].append((-int(votes), begin, end if end in known and end > begin else begin))
    return {k: sorted(v)[:REFERENCES_PER_VERSE] for k, v in found.items()}


def main():
    root, output = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    for name, commit in PINS.items():
        actual = subprocess.check_output(['git', '-C', str(root / name), 'rev-parse', 'HEAD'], text=True).strip()
        assert actual == commit, f'{name} is at {actual}, expected {commit}'
    kjv = read_osis(root / 'open-bibles/eng-kjv.osis.xml')
    web = read_usfx(root / 'open-bibles/eng-web.usfx.xml')
    bsb = read_usfx(root / 'open-bibles/eng-bsb.usfx.xml')
    copies = root / 'bible_databases/formats/json'
    corrected = correct_kjv(kjv, [read_json(copies / 'KJV.json'), read_json(copies / 'KJVPCE.json'),
                                 read_chapters(root / 'Bible-kjv')])
    kjv.update(corrected)
    kjv.update(correct_capitals(kjv, read_chapters(root / 'Bible-kjv')))
    kjv, web, bsb = ({verse: tidy(text) for verse, text in edition.items()} for edition in (kjv, web, bsb))
    words = {**read_hebrew(root / 'morphhb/wlc'),
             **read_greek(root / 'byzantine-majority-text/editions/rp2018-2023/csv/strongs/no-parsing')}
    lexicon = read_lexicon(root)
    references = read_references(root / 'bible_databases/sources/extras/cross_references.txt', kjv)
    output.unlink(missing_ok=True)
    db = sqlite3.connect(output)
    db.executescript('''
        PRAGMA page_size = 4096;
        CREATE TABLE verses (id INTEGER PRIMARY KEY, kjv TEXT, web TEXT, bsb TEXT, words TEXT, refs TEXT);
        CREATE TABLE lexicon (id TEXT PRIMARY KEY, lemma TEXT, translit TEXT, pron TEXT, meaning TEXT, usage TEXT) WITHOUT ROWID;
    ''')
    used = set()
    for verse in sorted(set(kjv) | set(web) | set(bsb)):
        numbers = [n for n in dict.fromkeys(words.get(verse, [])) if n in lexicon]
        used.update(numbers)
        refs = ','.join(f'{a}-{b}' if b != a else str(a) for _, a, b in references.get(verse, []))
        db.execute('INSERT INTO verses VALUES (?,?,?,?,?,?)', (verse, kjv.get(verse), web.get(verse), bsb.get(verse),
                                                               ' '.join(numbers) or None, refs or None))
    db.executemany('INSERT INTO lexicon VALUES (?,?,?,?,?,?)', [(k, *lexicon[k]) for k in sorted(used)])
    db.commit()
    db.execute('VACUUM')
    db.close()
    print(f'{len(corrected)} KJV verses corrected; {len(kjv)} KJV, {len(web)} WEB, {len(bsb)} BSB verses; {len(references)} with references; '
          f'{sum(bool(words.get(v)) for v in kjv)} with original words; {len(used)} lexicon entries; '
          f'{output.stat().st_size / 1e6:.1f} MB')


if __name__ == '__main__':
    main()
