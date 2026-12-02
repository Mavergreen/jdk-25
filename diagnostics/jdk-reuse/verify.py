"""Temporary, fixed-input JDK PR6 validation; not a release entry point."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import subprocess
import zipfile

REPO = "Mavergreen/jdk-25"
RUN = 46748584199
SOURCE = "0247b7c1e92dad50222ab64dc16a0158837361ed"
REPAIRED = "5aeb7e870c9e23abc09eb996ef8b039b57781edf"
JOBS = {"source": 143036642302, "tests": 143036644904, "build": 143036642728,
        "version-check": 143036726039}
ARTIFACTS = {
    "image": (15549651597, "41e76143b30e4bac62860f29456b035536340d342ae246bf6755951534c9cec5"),
    "test-natives": (15549370948, "5e7664f8672b1c80074c077334dd0c9c367a78aba6040805b4769df3f221eb1a"),
    "jtreg": (15550086057, "cbf628800545678744440460af457e613bdb6557c8946459ea53ece3777dd857"),
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def verify_metadata(run, jobs, artifacts):
    require(run["id"] == RUN and run["head_sha"] == SOURCE
            and run["repository"]["full_name"] == REPO, "wrong source run/repository/head")
    for name, identity in JOBS.items():
        matches = [j for j in jobs["jobs"] if j["id"] == identity and j["name"] == name]
        require(len(matches) == 1 and matches[0]["conclusion"] == "success"
                and matches[0]["status"] == "completed", "source job not successful: " + name)
    for name, (identity, digest) in ARTIFACTS.items():
        matches = [a for a in artifacts["artifacts"] if a["id"] == identity and a["name"] == name]
        require(len(matches) == 1, "missing/ambiguous artifact: " + name)
        a = matches[0]
        require(not a["expired"] and a["digest"] == "sha256:" + digest
                and a["workflow_run"]["id"] == RUN and a["workflow_run"]["head_sha"] == SOURCE,
                "artifact provenance mismatch: " + name)


def unpack_verified(data, digest, member, destination):
    require(hashlib.sha256(data).hexdigest() == digest, "artifact ZIP checksum mismatch")
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        require(z.namelist() == [member], "unexpected artifact ZIP members")
        payload = z.read(member)
    destination.mkdir(parents=True, exist_ok=False)
    (destination / member).write_bytes(payload)


def gh(path):
    return subprocess.check_output(["gh", "api", "repos/" + REPO + "/" + path])


def verify_tree():
    # Only the reviewed CMake deletion may differ in production inputs. The temporary
    # harness itself is reviewed separately and is never a production template change.
    expected = subprocess.check_output(["git", "diff", SOURCE, REPAIRED, "--", ".github/workflows/release.yml"])
    require(expected.count(b"\n-      CMAKE: /usr/bin/cmake\n") == 1
            and subprocess.check_output(["git", "diff", "--numstat", SOURCE, REPAIRED]).strip()
            == b"0\t1\t.github/workflows/release.yml", "unexpected repair delta")
    subprocess.run(["git", "diff", "--exit-code", REPAIRED, "--", ".",
                    ":(exclude).github/workflows/jdk-reuse-diagnostic.yml",
                    ":(exclude)diagnostics/jdk-reuse/**"], check=True)


def main():
    p = argparse.ArgumentParser(__doc__)
    p.add_argument("--out", required=True, type=Path)
    args = p.parse_args()
    verify_tree()
    evidence = {
        "run": json.loads(gh(f"actions/runs/{RUN}")),
        "jobs": json.loads(gh(f"actions/runs/{RUN}/attempts/4/jobs?per_page=100")),
        "artifacts": json.loads(gh(f"actions/runs/{RUN}/artifacts?per_page=100")),
    }
    verify_metadata(evidence["run"], evidence["jobs"], evidence["artifacts"])
    args.out.mkdir(parents=True, exist_ok=False)
    (args.out / "provenance.json").write_text(json.dumps(evidence, indent=2) + "\n")
    for name, (identity, digest) in ARTIFACTS.items():
        unpack_verified(gh(f"actions/artifacts/{identity}/zip"), digest,
                        name + ".tar.gz", args.out / name)
        print(f"Verified {name}: artifact {identity}, ZIP sha256:{digest}")
    print(f"Native inputs: {REPO} run {RUN} attempt 4, source {SOURCE}; version 25.0.5.1-mavericks.1")


if __name__ == "__main__":
    main()
