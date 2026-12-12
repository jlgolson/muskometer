import unittest

from publish_holdings import build


class PublicationTests(unittest.TestCase):
    def test_bad_profile_does_not_erase_last_good_or_block_others(self):
        prior = {'shares': {'GOOGL': 123}, 'asOf': {'GOOGL': '2026-10-30'}, 'checkedAt': 1}
        fact = {'shares': 300, 'periodEnd': '2026-10-15', 'filed': '2026-10-22'}
        last = {'people': {'brin': prior, 'page': prior}, 'outstanding': {'TSLA': fact}}
        changes = {'page': {'source': 'Form 4', 'shares': {'GOOGL': 555}, 'asOf': {'GOOGL': '2026-11-12'}}}
        result = build(last, None, changes, 2, self.fail)
        self.assertEqual(result['people']['brin'], prior)
        self.assertEqual(result['people']['page']['checkedAt'], 2)
        self.assertEqual(result['people']['page']['shares'], {'GOOGL': 555})
        self.assertEqual(result['outstanding']['TSLA'], fact)
        self.assertEqual(last['people']['page'], prior)

    def test_rejects_ownership_and_issuer_rollback(self):
        prior = {'shares': {'SPCX': 15, 'TSLA': 35}, 'asOf': {'SPCX': '2026-07-01', 'TSLA': '2026-08-02'}}
        old_fact = {'shares': 40, 'periodEnd': '2026-10-15', 'filed': '2026-10-22'}
        last = {'people': {'musk': prior}, 'outstanding': {'TSLA': old_fact}}
        incoming = {'people': {'musk': {'asOf': {'SPCX': '2026-08-01', 'TSLA': '2026-08-01'}}},
                    'outstanding': {'TSLA': dict(old_fact, periodEnd='2026-09-15', shares=7)}}
        errors = []
        result = build(last, incoming, {}, 42, lambda p, reason: errors.append(p))
        self.assertEqual(errors, ['musk'])
        self.assertEqual(result['people']['musk'], prior)
        self.assertEqual(result['outstanding']['TSLA'], old_fact)
