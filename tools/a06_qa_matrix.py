"""Collect independent QA outcomes without turning a failing run into PASS."""
import contextlib
import io
import re

ENGINE_ERROR = re.compile(r"(?:^|\s)(?:SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed|Import failed)", re.I | re.M)


def execute_matrix(suites, invoke, output_dir):
    """invoke(path, receipt) -> exit status; output is retained per suite."""
    output_dir.mkdir(parents=True, exist_ok=True)
    results = []
    for path, receipt in suites:
        stream = io.StringIO()
        exception = None
        code = None
        try:
            with contextlib.redirect_stdout(stream), contextlib.redirect_stderr(stream):
                code = invoke(path, receipt)
        except Exception as error:
            exception = f"{type(error).__name__}: {error}"
        log = stream.getvalue()
        if exception:
            log += "\nQA exception: " + exception + "\n"
        name = path.rsplit('/', 1)[-1].removesuffix('.gd') + '.log'
        (output_dir / name).write_text(log, encoding='utf-8')
        fatal = bool(ENGINE_ERROR.search(log))
        success = type(code) is int and code == 0 and not fatal and exception is None
        results.append(dict(path=path, exit_code=code, engine_error=fatal,
                            exception=exception, passed=success, log=name))
        print(f"{'PASS' if success else 'FAIL'} matrix suite: {path}", flush=True)
    return results
