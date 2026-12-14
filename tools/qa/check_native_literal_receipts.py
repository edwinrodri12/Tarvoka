#!/usr/bin/env python3
"""Opt-in static check for direct literal Godot QA receipts in simple CI shell blocks.

Not a GDScript compiler, execution check, or replacement for exact stdout gates.
Reject unsupported/dynamic receipt declarations instead of silently skipping them.
"""
import argparse
import ast
import io
from pathlib import Path
import re
import shlex
import sys
import tokenize
import unittest

TEST = re.compile(r"tests/(?:[A-Za-z0-9_.-]+/)*test_[A-Za-z0-9_.-]+\.gd\Z")
RUNNER = "tools/run_isolated_godot_qa.py"


def valid_test(name):
    return isinstance(name, str) and TEST.fullmatch(name) and not {".", ".."}.intersection(name.split("/"))


def require(condition, message):
    if not condition:
        raise ValueError(message)


def declared(source):
    """Only standalone print of a single ordinary literal, outside comments/strings."""
    lines = source.splitlines()
    tokens = list(tokenize.generate_tokens(io.StringIO(source).readline))
    found = set()
    for i, t in enumerate(tokens[:-4]):
        if t.type != tokenize.NAME or t.string != "print":
            continue
        if lines[t.start[0]-1][:t.start[1]].strip():
            continue
        a, b, c, d = tokens[i+1:i+5]
        if a.string != "(" or b.type != tokenize.STRING or c.string != ")":
            continue
        if d.type not in (tokenize.NEWLINE, tokenize.COMMENT, tokenize.ENDMARKER):
            continue
        # Exclude prefixed or triple-quoted strings and escaped/dynamic formats.
        if not b.string.startswith(('"', "'")) or b.string.startswith(('"""', "'''")) or "\\" in b.string:
            continue
        value = ast.literal_eval(b.string)
        if isinstance(value, str) and value.startswith("PASS ") and "\n" not in value:
            found.add(value)
    return found


def requirements(workflow):
    """Narrow parser for the repository's t=tests/... and Python runner commands."""
    result = []
    current = None
    pending = ""
    for raw in workflow.splitlines():
        line = raw.strip()
        if not pending and (line.startswith("- name:") or line.startswith("run:")):
            current = None
        if not pending and line.startswith("t="):
            words = shlex.split(line, comments=True)
            require(len(words) == 1 and valid_test(words[0][2:]), "unsupported test variable: " + line)
            current = words[0][2:]
            continue
        if not pending and not line.startswith("python3 " + RUNNER):
            if "--require-receipt" in line:
                raise ValueError("unsupported receipt command: " + line)
            continue
        pending += line[:-1].rstrip() + " " if line.endswith("\\") else line
        if line.endswith("\\"):
            continue
        words = shlex.split(pending, comments=True)
        pending = ""
        require(words[:2] == ["python3", RUNNER], "unsupported runner command")
        for i, word in enumerate(words):
            if word != "--require-receipt":
                continue
            require(i+2 < len(words), "incomplete --require-receipt")
            script, receipt = words[i+1:i+3]
            if script in ("$t", "${t}"):
                script = current
            require(valid_test(script), "unresolved receipt test path")
            require(receipt.startswith("PASS ") and receipt.strip() == receipt and "\n" not in receipt and "$" not in receipt, "nonliteral receipt")
            result.append((script, receipt))
    require(not pending, "unterminated runner command")
    require(result, "no supported literal receipt requirements found")
    require(len(result) == len(set(result)), "duplicate receipt requirement in workflow")
    return result


def verify(project, workflow):
    root = Path(project).resolve(strict=True)
    expected = requirements(Path(workflow).read_text(encoding="utf-8"))
    cache = {}
    missing = []
    for name, receipt in expected:
        if name not in cache:
            path = (root / name).resolve(strict=True)
            require(path.is_relative_to(root / "tests") and path.is_file(), "unsafe test path: " + name)
            cache[name] = declared(path.read_text(encoding="utf-8"))
        if receipt not in cache[name]:
            missing.append((name, receipt))
    require(not missing, "missing direct literal print declarations: " + repr(missing))
    return len(cache), len(expected)


class Tests(unittest.TestCase):
    def test_literal(self):
        src = 'extends SceneTree\nfunc _run():\n    print("PASS direct") # note\n    print(\'PASS other\')\n'
        self.assertEqual(declared(src), {"PASS direct", "PASS other"})

    def test_not_declarations(self):
        src = '''extends SceneTree
func _run():
    # print("PASS comment")
    var note = """
    print("PASS embedded")
    """
    other.print("PASS method")
    print("PASS dynamic " + str(1))
    print("PASS prefix", 1)
    print("PASS suffix"); quit()
'''
        self.assertEqual(declared(src), set())

    def test_workflow(self):
        src = '    run: |\n      t=tests/test_one.gd\n      python3 tools/run_isolated_godot_qa.py --godot "$engine" \\\n        --require-receipt "$t" \'PASS first\' --require-receipt tests/test_two.gd \'PASS second\' "$t" | tee x\n'
        self.assertEqual(requirements(src), [("tests/test_one.gd", "PASS first"), ("tests/test_two.gd", "PASS second")])

    def test_refuse_unknown(self):
        for src in ['python3 tools/run_isolated_godot_qa.py --require-receipt "$t" "PASS missing"',
                    'python3 tools/run_isolated_godot_qa.py --require-receipt tests/../test_x.gd "PASS wrong"',
                    'python3 tools/run_isolated_godot_qa.py --require-receipt tests/test_x.gd "PASS $value"',
                    'echo --require-receipt tests/test_x.gd "PASS not executed"',
                    'python3 tools/run_isolated_godot_qa.py --require-receipt tests/test_x.gd "PASS one" --require-receipt tests/test_x.gd "PASS one"']:
            with self.subTest(src=src), self.assertRaises(ValueError):
                requirements(src)

    def test_project(self):
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "tests").mkdir()
            (root / "tests/test_x.gd").write_text('func _run():\n    print("PASS yes")\n')
            flow = root / "flow.yml"
            flow.write_text('python3 tools/run_isolated_godot_qa.py --require-receipt tests/test_x.gd "PASS yes" tests/test_x.gd\n')
            self.assertEqual(verify(root, flow), (1, 1))
            flow.write_text(flow.read_text().replace("PASS yes", "PASS absent"))
            with self.assertRaisesRegex(ValueError, "missing direct literal"):
                verify(root, flow)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path.cwd())
    parser.add_argument("--workflow", type=Path)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        suite = unittest.defaultTestLoader.loadTestsFromTestCase(Tests)
        return 0 if unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful() else 1
    if args.workflow is None:
        parser.error("--workflow required unless --self-test")
    try:
        suites, count = verify(args.project, args.workflow)
    except (ValueError, OSError, SyntaxError, tokenize.TokenError) as exc:
        print("Static receipt preflight refused: " + str(exc), file=sys.stderr)
        return 1
    print(f"Literal declarations present: {count} requirements in {suites} suites; execution still required")
    return 0


if __name__ == "__main__":
    sys.exit(main())
