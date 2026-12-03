import copy
import unittest

from verify_contracts import validate_trace


class TraceValidationTests(unittest.TestCase):
    def setUp(self):
        self.trace = {
            "requirements": [{"id": "L-01", "screens": ["Learn"], "tests": ["AT-01"]}],
            "acceptance": [{"id": "AC-01", "testID": "AT-01", "status": "planned"}],
        }

    def test_complete_mapping_is_valid(self):
        self.assertEqual(validate_trace(self.trace, {"L-01"}, {"AC-01"}), [])

    def test_missing_requirement_cannot_pass(self):
        self.assertTrue(validate_trace(self.trace, {"L-01", "L-02"}, {"AC-01"}))

    def test_duplicate_requirement_cannot_hide_a_gap(self):
        self.trace["requirements"].append(copy.deepcopy(self.trace["requirements"][0]))
        self.assertTrue(validate_trace(self.trace, {"L-01"}, {"AC-01"}))

    def test_unknown_test_reference_fails(self):
        self.trace["requirements"][0]["tests"] = ["AT-99"]
        self.assertTrue(validate_trace(self.trace, {"L-01"}, {"AC-01"}))

    def test_empty_screen_or_test_mapping_fails(self):
        self.trace["requirements"][0]["screens"] = []
        self.trace["requirements"][0]["tests"] = []
        self.assertTrue(validate_trace(self.trace, {"L-01"}, {"AC-01"}))

    def test_unperformed_acceptance_cannot_be_marked_passed(self):
        self.trace["acceptance"][0]["status"] = "passed"
        self.assertTrue(validate_trace(self.trace, {"L-01"}, {"AC-01"}))


if __name__ == "__main__":
    unittest.main()
