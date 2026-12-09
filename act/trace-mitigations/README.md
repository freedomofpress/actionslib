# freedomofpress/actionslib/act/trace-mitigations

This action finds Python, Rust, and JS/TS tests tagged with SecureDrop threat-model
mitigation IDs (like `MITIG52` or `MITIGQW3`). It fails CI when a mitigation that used to
have tests is left without any. It reads source from git and doesn't run the tests. Its
output names mitigations by ID only, since their titles live in the
[threat model](https://github.com/freedomofpress/securedrop-threat-model).

The inputs are described in [`action.yml`](action.yml). For pull requests, use the
[`trace-mitigations` reusable workflow](../../.github/workflows/trace-mitigations.yaml),
which checks out the repo and runs this action.

## Tagging Tests

### Python

Add the `mitigates` mark to a test function or class, or to a module's or class's
`pytestmark`. If you mark a class or module, every `test*` function inside it is tagged.

```python
@pytest.mark.mitigates("MITIG1", "MITIG2")
def test_apparmor_enforced(host): ...
```

If your repo runs pytest with `--strict-markers`, you'll need to register the marker:
`mitigates(*ids): threat-model mitigations this test verifies`.

### Rust and JS/TS

Put a `mitigates:` comment directly above the test. In Rust the test is a `fn` with
`#[test]` or a similar attribute like `#[tokio::test]`. In JS/TS it's an `it`, `test`,
`describe`, or `suite` call, including forms like `it.each(...)`. Comments, other tags,
and Rust attributes can go between the tag and the test, but a blank line or code can't.
In Rust, attributes can also go above the tag.

```rust
// mitigates: MITIG1, MITIG2
#[test]
fn test_rejects_unknown_fields() {}
```

```ts
// mitigates: MITIG3
it("rejects unknown fields", () => {});
```

The scan reads these files line by line, so it doesn't know where a block ends. A tag on a
`describe` counts as one test, and a tag on a Rust `mod` counts as one test named
`tag at line N`.

If the scan doesn't recognize what's below a tag (an `#[rstest]` fn or a `mod`, for
example), the tag is still counted as a test named `tag at line N`, and the action adds a
warning on that line.

## Coverage

A tagged test doesn't count if it's skipped or expected to fail:

- **Python:** the test, its class, or its module is marked `skip`, `skipif`, or `xfail`.
  Other marks, like `skip_in_prod`, are ignored.
- **Rust:** the test has `#[ignore]` or `#[cfg_attr(..., ignore)]`.
- **JS/TS:** the call is `xit`, `xtest`, or `xdescribe`, or uses `.skip`, `.todo`,
  `.fails`, `.skipIf`, or `.runIf`.

Conditional skips count as skipped too, since the scan has no way to evaluate the
condition.

The scan misses skips that happen at runtime, like `pytest.skip()` or marks passed through
`pytest.param`. It also misses a skip on an enclosing `describe`, so a tagged `it` inside
`describe.skip(...)` still counts.

When `base` is set, the action fails if a mitigation had at least one test at base and has
none at head (for example because its only test was deleted). If only some of a
mitigation's tests were removed, it shows up in the job summary but doesn't fail the
check. To remove a mitigation's last test on purpose, add `ID: reason` to
`.github/mitigation-exceptions.txt` in the same pull request.

At head, the check fails on a tagged file that can't be parsed, or on a `mitigates` mark
or comment with a missing or malformed ID. At base, these are only warnings, so they can't
block the pull request that fixes them.

If `base` isn't in the checkout, the action fetches it from `origin`. The fetch doesn't
use credentials, so this only works for public repos.

Without `base`, the action just scans for tags. To save the results as JSON, run the
script directly with `--json-output` (and `--repo-name` for the links). Each ID under
`mitigations` lists its tests with the same keys as
[threat-modeling-ssg](https://github.com/freedomofpress/threat-modeling-ssg/)'s `TestRef`
(`repo`, `path`, `name`, `line`, `url`). Skipped tests are left out. The scan checks the
format of each ID but doesn't look it up in the threat model.

## Example Usage

To check pull requests and merge-queue entries:

```yaml
on:
  pull_request:
  merge_group:

permissions: {}

jobs:
  trace-mitigations:
    permissions:
      contents: read
    uses: freedomofpress/actionslib/.github/workflows/trace-mitigations.yaml@main
```

If your repo's zizmor config restricts unpinned `uses:`, allow this workflow there.

To run the script or its tests locally:

```sh
python3 act/trace-mitigations/trace_mitigations.py --path ../securedrop --base origin/develop
python3 act/trace-mitigations/trace_mitigations.py --path ../securedrop \
    --repo-name freedomofpress/securedrop --json-output securedrop.json
python3 -m unittest discover -s act/trace-mitigations
```
