"""Build the public snapshot locally. Only the Actions workflow can publish it."""
import argparse
import json
from pathlib import Path
import subprocess
import sys
import time
from urllib.request import Request, urlopen
from urllib.parse import urlsplit

from other_holdings import refresh


def get(url):
    parts = urlsplit(url)
    if parts.scheme != 'https' or parts.netloc not in ('www.sec.gov', 'data.sec.gov'):
        raise ValueError('Unexpected filing URL')
    time.sleep(0.25)
    request = Request(url, headers={'User-Agent': 'Muskometer/1.0 (info@muskometer.org; https://muskometer.org)'})
    with urlopen(request, timeout=30) as response:
        data = response.read(8_000_001)
        if len(data) > 8_000_000:
            raise ValueError('Unexpectedly large SEC response')
        return data


def build(previous, musk, others, now, report):
    people = previous.get('people', {}).copy()
    facts = previous.get('outstanding', {}).copy()
    positions = {}
    for person, row in others.items():
        positions[person] = dict(row, checkedAt=now)
    if musk:
        # Use the publication timestamp for every successful check. Entries
        # retained after a failure keep their previous timestamp.
        positions['musk'] = dict(musk['people']['musk'], checkedAt=now)
        for symbol, fact in musk['outstanding'].items():
            old = facts.get(symbol, {})
            if (fact['periodEnd'], fact['filed']) >= (old.get('periodEnd', ''), old.get('filed', '')):
                facts[symbol] = fact
    for person, row in positions.items():
        old = people.get(person, {})
        if any(row['asOf'].get(key, '') < date for key, date in old.get('asOf', {}).items()):
            report(person, 'Filing dates went backwards')
            continue
        people[person] = row
    return dict(version=3, generatedAt=now, people=people, outstanding=facts)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('checker')
    parser.add_argument('output', type=Path)
    parser.add_argument('--previous', type=Path)
    args = parser.parse_args()
    validate = [args.checker, '--validate']
    previous = {}
    if args.previous:
        validate.append(args.previous)
        subprocess.run(validate, check=True)
        previous = json.loads(args.previous.read_text())

    failures = []

    def report(person, reason):
        failures.append(person)
        print(f'Review required for {person}. {reason!r}', file=sys.stderr)

    try:
        musk = json.loads(subprocess.check_output([args.checker], timeout=480))
    except (subprocess.SubprocessError, ValueError) as error:
        report('musk', error)
        musk = None
    others = refresh(get, on_error=report)
    snapshot = build(previous, musk, others, int(time.time()), report)
    if not musk and not others:
        raise SystemExit('No successful updates')
    # A failed profile keeps its previous check date. Without a complete
    # baseline the shared Swift validator blocks the first publication.
    candidate = args.output.with_suffix('.candidate')
    candidate.write_text(json.dumps(snapshot, indent=2, sort_keys=True) + '\n')
    subprocess.run(validate + [candidate], check=True)
    candidate.replace(args.output)
    if failures:
        # The workflow can publish verified changes and still flag review.
        return 2
    return 0


if __name__ == '__main__':
    sys.exit(main())
