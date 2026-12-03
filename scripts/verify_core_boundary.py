"""Small import guard for Core; independent Swift build remains required."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CORE = ROOT / 'ios/Packages/TravelCore/Sources/TravelCore'


def forbidden_imports(source):
    source = re.sub(r'/\*.*?\*/|//[^\n]*', '', source, flags=re.DOTALL)
    modules = re.findall(
        r'\bimport\s+(?:(?:class|struct|enum|protocol|func|var|typealias)\s+)?([A-Za-z_]\w*)',
        source,
    )
    return [module for module in modules if module != 'Foundation']


if __name__ == '__main__':
    files = list(CORE.rglob('*.swift'))
    if not files:
        raise SystemExit('FAIL: no Core Swift sources')
    errors = [f'{path.relative_to(ROOT)}: {module}'
              for path in files for module in forbidden_imports(path.read_text())]
    if errors:
        raise SystemExit('FAIL: forbidden Core imports\n' + '\n'.join(errors))
    print(f'PASS: {len(files)} Core files; Foundation-only imports')
