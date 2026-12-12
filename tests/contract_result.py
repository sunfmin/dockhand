"""Truefit compares stdout and exit on real runs. On stand-in runs a
wrapper that crashes, or prints a wrong answer, still counts as 'ran'.
Give the enclosing gate positive evidence from this invocation alone.
"""
import json
import os
from pathlib import Path
import sys


def report(answer, expected, code=0, expected_code=0):
    print(answer)
    log = os.getenv("DOCKHAND_CASES")
    if log and (answer, code) == (expected, expected_code):
        program, case = sys.argv[1:]
        with open(log, "a") as stream:
            print(json.dumps([str(Path(program).resolve()), case, os.getenv("TRUEFIT_FAULT")]),
                  file=stream)
    sys.exit(code)
