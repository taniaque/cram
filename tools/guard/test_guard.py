#!/usr/bin/env python3
"""Proves the guard blocks fake keys, in a throwaway repo. The fake keys are made at run time."""
import base64
import os
import random
import string
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ALNUM = string.ascii_letters + string.digits
rng = random.Random(7)  # the same fake keys on every run
STEP, MISTRAL = ("".join(rng.choice(ALNUM) for _ in range(n)) for n in (64, 32))
results = []


def run(cwd, *cmd, env=None, data=None):
    p = subprocess.run(cmd, cwd=cwd, input=data, env=env, text=True,
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    return p.returncode, p.stdout


def check(name, code, output, blocked):
    leaked = any(k[i:i + 8] in output for k in (STEP, MISTRAL) for i in range(len(k) - 7))
    ok = (code != 0) == blocked and not leaked and ("guard: BLOCKED" in output) == blocked
    results.append(ok)
    print(f"{'ok  ' if ok else 'FAIL'} {name}: {'blocked' if code else 'allowed'}"
          f"{', KEY SHOWN IN OUTPUT' if leaked else ''}")
    if not ok and not leaked:
        print(output)


with tempfile.TemporaryDirectory() as tmp:
    repo, ops, remote = (os.path.join(tmp, d) for d in ("repo", "ops", "remote.git"))
    clean = {k: v for k, v in os.environ.items()
             if not k.startswith("GIT_") and k not in ("STEP_API_KEY", "MISTRAL_API_KEY", "CRAM_LEAD")}
    known = dict(clean, STEP_API_KEY=STEP, MISTRAL_API_KEY=MISTRAL, CRAM_LEAD="1")
    os.makedirs(os.path.join(repo, "tools", "guard"))
    os.makedirs(ops)
    run(tmp, "git", "init", "-q", "--bare", remote)
    run(repo, "git", "init", "-q", "-b", "main")
    run(repo, "git", "config", "user.name", "tester")
    run(repo, "git", "config", "user.email", "1+tester@users.noreply.github.com")
    run(repo, "git", "remote", "add", "origin", remote)
    for f in ("guard.py", "install.sh"):
        run(tmp, "cp", os.path.join(HERE, f), os.path.join(repo, "tools", "guard", f))
    with open(os.path.join(ops, "private-words.txt"), "w") as f:
        f.write("Quentin Placeholder\n")
    run(repo, "sh", "tools/guard/install.sh", ops)

    def commit(text, env, name="notes.txt", message="Test", extra=()):
        with open(os.path.join(repo, name), "w") as f:
            f.write(text)
        run(repo, "git", "add", "-f", name, env=env)
        code, out = run(repo, "git", *extra, "commit", "-m", message, env=env)
        if code:
            run(repo, "git", "rm", "-q", "--cached", "-f", name, env=env)
            os.remove(os.path.join(repo, name))
        return code, out

    check("ordinary file", *commit("Coffee with Amina. Follow up in 2 weeks.\n", known), False)
    check("ordinary Swift", *commit("func calendarDayRejectsDatesThatDoNotExist() {}\n"
                                    "func importOf5000PeopleStaysQuickEnough() {}\n",
                                    clean, "A.swift"), False)
    check("StepFun key, exact value", *commit(f"x {STEP} y\n", known), True)
    check("Mistral key, exact value", *commit(f"x {MISTRAL} y\n", known), True)
    check("only part of a key", *commit(f"{STEP[5:25]}\n", known), True)
    check("key split over lines", *commit("\n".join(f'"{MISTRAL[i:i + 6]}" +' for i in range(0, 32, 6)), known), True)
    check("key hidden as base64", *commit(base64.b64encode(f"id:{STEP}".encode()).decode()[:60], known), True)
    check("key in a commit message", *commit("fine\n", known, message=f"use {MISTRAL}"), True)
    check("StepFun-shaped key, value unknown", *commit(f"{STEP}\n", clean), True)
    check("Mistral-shaped key, value unknown", *commit(f"token {MISTRAL}\n", clean), True)
    check("sk- style key, value unknown", *commit("sk-" + "a1" * 16 + "\n", clean), True)
    check("contacts file", *commit("BEGIN:VCARD\n", clean, "people.vcf"), True)
    check(".env file", *commit("A=1\n", clean, ".env"), True)
    check("private name", *commit("By quentin placeholder\n", clean), True)
    check("personal email on commit",
          *commit("hello\n", clean, extra=("-c", "user.email=someone@example.com")), True)

    push = ("git", "push", "-q", "origin", "main")
    check("push by a worker", *run(repo, *push, env=clean), True)
    check("clean push by the lead", *run(repo, *push, env=known), False)
    # Put a key in the history behind the guard's back, then delete it in a later commit.
    with open(os.path.join(repo, "old.txt"), "w") as f:
        f.write(STEP)
    run(repo, "git", "add", "old.txt")
    run(repo, "git", "commit", "-q", "--no-verify", "-m", "Add")
    run(repo, "git", "rm", "-q", "old.txt")
    run(repo, "git", "commit", "-q", "--no-verify", "-m", "Remove")
    check("push with a key deleted in a later commit", *run(repo, *push, env=known), True)
    check("same, value unknown", *run(repo, *push, env=dict(clean, CRAM_LEAD="1")), True)

print(f"{sum(results)} of {len(results)} checks passed")
sys.exit(0 if all(results) else 1)
