"""Exercise the normal audit fixture with explicit unqualified profiles."""
import unittest
import test_verification_audit as fixture

class ProfileAuditTests(unittest.TestCase):
    def setUp(self):
        self.base = fixture.AuditTests('test_current')
        self.base.setUp()
        self.addCleanup(self.base.doCleanups)

    def write(self, **overrides):
        data = dict(schema_version=1, mode='rapid-accelerator', fast_restart='off',
                    rapid_up_to_date_check='on', qualified=False)
        data.update(overrides)
        fixture.vp.write_json(self.base.run/'execution_profile.json',data)
        self.base.finalize()

    def test_explicit_profile_cannot_be_current(self):
        self.write()
        result=self.base.audit()
        self.assertEqual(result['integrity'],'PASS')
        self.assertEqual(result['status'],'UNDETERMINED')
        self.assertEqual(result['execution_profile']['mode'],'rapid-accelerator')

    def test_profile_remains_unqualified_even_with_changed_sources(self):
        self.write(mode='normal',rapid_up_to_date_check='not_applicable')
        self.base.state['files']['model.slx']='changed'
        self.assertEqual(self.base.audit()['status'],'UNDETERMINED')

    def test_invalid_claim_rejected(self):
        self.write(qualified=True)
        self.assertEqual(self.base.audit()['integrity'],'FAIL')

    def test_unsafe_rapid_check_rejected(self):
        self.write(rapid_up_to_date_check='off')
        self.assertEqual(self.base.audit()['integrity'],'FAIL')

    def test_tampering_rejected(self):
        self.write()
        (self.base.run/'execution_profile.json').write_text('{}')
        self.assertEqual(self.base.audit()['integrity'],'FAIL')
