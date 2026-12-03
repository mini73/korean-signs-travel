import unittest
from verify_core_boundary import forbidden_imports


class CoreBoundaryTests(unittest.TestCase):
    def test_foundation_value_types_are_allowed(self):
        self.assertEqual(forbidden_imports('import Foundation\nstruct Day {}'), [])

    def test_ui_db_and_network_imports_are_rejected(self):
        for module in ('SwiftUI', 'UIKit', 'CoreData', 'FoundationNetworking'):
            with self.subTest(module=module):
                self.assertEqual(forbidden_imports(f'import {module}'), [module])

    def test_conditional_attributed_and_scoped_imports_are_rejected(self):
        source = '#if canImport(UIKit)\n@preconcurrency import UIKit\n#endif\nimport class CoreData.NSManagedObject'
        self.assertEqual(forbidden_imports(source), ['UIKit', 'CoreData'])

    def test_comment_only_import_is_not_a_dependency(self):
        self.assertEqual(forbidden_imports('// import SwiftUI\n/* import CoreData */\nimport Foundation'), [])
