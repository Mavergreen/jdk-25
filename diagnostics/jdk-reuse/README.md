# Temporary JDK PR6 artifact-reuse diagnostic

Never merge this directory or `jdk-reuse-diagnostic.yml` into the production template. The production repair is the separate commit `5aeb7e870c9e23abc09eb996ef8b039b57781edf`, deleting only the package job's inherited `CMAKE=/usr/bin/cmake`.

This harness implements the approved [reuse sequence](/private/tmp/jdk-cmake-repair-evidence/reuse-plan.md). It retains split evidence: native fixtures and compilation at source `0247b7c1e92dad50222ab64dc16a0158837361ed`, packaging and VM tests at the diagnostic candidate. It does not turn the original failed release run green or satisfy publication requirements by itself.

## Inputs and trust boundary

`verify.py` fixes source run 46748584199, its attempt-4 source/tests/build/version-check job IDs and success states, all three artifact IDs and ZIP SHA-256 digests, source head, and original version `25.0.5.1-mavericks.1`. It checks the live read-only API records, validates all ZIP bytes before extracting their single expected member, and rejects production input changes beyond the reviewed CMake deletion. Only this temporary workflow and directory may differ from the repaired production tree. A failed check stops packaging. The script intentionally has no configurable source run, version, artifact, or checksum input.

The package job verifies originals once, then uploads the verified original test-natives/jtreg bytes as `verified-test-inputs` for the two VM legs. `native-input-provenance` retains the original API metadata. The original `image.tar.gz` includes unchanged native build-info. Artifact downloads are read-only; no native compilation runs.

Shipyard installation is pinned at the released `v1.0.1005` (commit `20ce3aca4d4c8ba03d0093512ee3abfa939368e7`). The install action derives its installed version from the ref, so this pin uses the release tag. The guest action uses the released `v1.0.111` (commit `35e53668e0a6bc0a809ee031ca1d4a9a080293be`). Both tags matched their shared `v1` aliases when checked on December 2. Existing package commands, real package-manifest checks, notes, unsigned stand-in feeds, conformance, tree-clean checks, and upload remain. The guest matrix, VM configuration, upgrade smoke, jtreg source pin, commands, failure behavior, logs and timeouts match release.yml. The diagnostic supplies the fixed version and verified inputs. It has no signing secret, signing/publish/retry job, native runner, or GitHub release write. The VM job retains packages:write for its VM cache.

## Local checks (no native build, artifact download or VM execution)

```sh
python3 diagnostics/jdk-reuse/test_verify.py
git diff --check
actionlint -shellcheck= .github/workflows/jdk-reuse-diagnostic.yml
```

Tests cover failed/missing native proofs, wrong repository/head/IDs/digests, expiration, ZIP checksum/member rejection, a real temporary Git repository with changed production input, exact copied guest job equivalence, and retained packaging commands. Recorded live metadata also passed the verifier separately. Local lint is syntax validation; it does not prove package or guest success.

## Remote execution, held for root review

There is no local dispatch and no workflow_dispatch registration dependency. The **only** trigger is a push to `diagnostic/jdk-pr6-reuse`. After review and explicit authorization, root can push this exact diagnostic commit to that remote branch. Do not open a PR for that branch: release.yml's pull_request event would start the normal native jobs. Do not push the diagnostic commit to main or linux-packaging. A dedicated branch push alone matches no production release trigger.

```sh
# Do not execute until the reviewed diagnostic run is authorized.
git push origin HEAD:refs/heads/diagnostic/jdk-pr6-reuse
```

Expected allocation: one Ubuntu package job, then two parallel Ubuntu VM jobs (hotspot and jdk), zero macOS runners. Package timeout is 60 minutes; each VM timeout is 300 minutes. The upper timeout allocation is 660 Ubuntu runner-minutes total; production estimates are roughly 70 minutes hotspot and 160 minutes jdk plus packaging/boot/copy overhead, with emulation possibly slower. Both guests use 4 virtual CPUs and 8192 MiB. Remote work is substantial and has not been started. The initial verified native artifact ZIP downloads total about 226 MB; normal pinned tools/SDK/VM image downloads remain additional.

All original artifacts must remain unexpired (seven-day retention from 2026-12-01); the harness fails if they expire. Preserve validation logs and provenance. After review, integrate only the production CMake fix; delete the remote diagnostic branch when no longer needed. Publication and promotion remain separate decisions under the unchanged production gates.
