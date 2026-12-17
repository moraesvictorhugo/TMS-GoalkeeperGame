"""Regression tests for context formation across participant/block boundaries."""

import unittest

import pandas as pd

from modules.prepare_trial_table import prepare_trial_table


class ContextFormationTests(unittest.TestCase):
    def setUp(self):
        # Include the reported 4 -> 5 boundary, a within-subject block boundary,
        # and two participants sharing a block number. Stored contexts are wrong
        # on purpose so the tests also detect accidental reuse of old labels.
        groups = [
            ("4", 6, 1, [1, 2, 1]),
            ("5", 1, 1, [0, 1, 0, 0, 2, 0, 1]),
            ("5", 2, 8, [0, 1, 2]),
            ("6", 2, 1, [1, 0]),
            ("7", 3, 1, [2, 0]),
        ]
        rows = []
        for volunteer, block, first_trial, events in groups:
            for offset, event in enumerate(events):
                rows.append({
                    "volunteer": volunteer,
                    "trial": first_trial + offset,
                    "block_info": block,
                    "type_block": "Pulse" if block in (2, 4, 6) else "noPulse",
                    "stochastic_chain": event,
                    "volunteer_choice": event,
                    "result": "correct",
                    "last_random_was_error": 0,
                    "context": "10",
                    "response_time": 0.5,
                    "MEPpp_FDI_µV": 100,
                    "MEPpp_FDS_µV": 80,
                    "relMean_MEPpp_FDI": 1,
                    "relMean_MEPpp_FDS": 1,
                })
        self.source = pd.DataFrame(rows).astype("string")

    def block_contexts(self, data, volunteer, block):
        rows = data.loc[
            data["volunteer"].eq(volunteer) & data["block_info"].eq(block)
        ]
        return rows["context"].fillna("missing").tolist()

    def test_reported_sequence_and_all_context_codes(self):
        data, _ = prepare_trial_table(self.source)
        self.assertEqual(
            self.block_contexts(data, "5", 1),
            ["missing", "missing", "1", "10", "00", "2", "20"],
        )
        starts = data.groupby(["volunteer", "block_info"], sort=False).head(1)
        self.assertTrue(starts["context"].isna().all())
        self.assertTrue(starts["context_status"].eq("not_formed").all())
        self.assertTrue(
            data["context_status"].eq("formed").eq(data["context"].notna()).all()
        )

    def test_previous_participant_cannot_change_the_next_contexts(self):
        original, _ = prepare_trial_table(self.source)
        changed = self.source.copy()
        tail = changed["volunteer"].eq("4") & changed["trial"].eq("3")
        changed.loc[tail, ["stochastic_chain", "volunteer_choice"]] = "2"
        rebuilt, _ = prepare_trial_table(changed)
        self.assertEqual(
            self.block_contexts(original, "5", 1),
            self.block_contexts(rebuilt, "5", 1),
        )
        self.assertEqual(self.block_contexts(rebuilt, "6", 2), ["missing", "1"])

    def test_previous_block_cannot_change_the_next_contexts(self):
        original, _ = prepare_trial_table(self.source)
        changed = self.source.copy()
        tail = changed["volunteer"].eq("5") & changed["trial"].eq("7")
        changed.loc[tail, ["stochastic_chain", "volunteer_choice"]] = "2"
        rebuilt, _ = prepare_trial_table(changed)
        self.assertEqual(self.block_contexts(rebuilt, "5", 2), ["missing", "missing", "1"])
        self.assertEqual(
            self.block_contexts(original, "5", 2),
            self.block_contexts(rebuilt, "5", 2),
        )

    def test_second_trial_can_form_a_single_event_context(self):
        data, _ = prepare_trial_table(self.source)
        self.assertEqual(self.block_contexts(data, "6", 2), ["missing", "1"])
        self.assertEqual(self.block_contexts(data, "7", 3), ["missing", "2"])

    def test_input_row_order_does_not_change_contexts(self):
        ordered, _ = prepare_trial_table(self.source)
        shuffled, _ = prepare_trial_table(self.source.sample(frac=1, random_state=17))
        columns = ["volunteer", "block_info", "trial", "context", "context_status"]
        pd.testing.assert_frame_equal(ordered[columns], shuffled[columns])


if __name__ == "__main__":
    unittest.main()
