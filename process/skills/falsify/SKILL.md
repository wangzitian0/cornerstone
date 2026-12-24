---
name: falsify
description: Use before you state a conclusion or call work done. Name the ways it could be wrong, run the cheapest checks, and report what was not verified.
---

# falsify: try to prove it wrong

1. Write the claim in one sentence.
2. Name three to five situations in which it is false.
3. For each, find the cheapest check against something this work did not write: the running program, an empty machine, the vendor's own documentation.
4. Run the checks. Quote the command and its output.
5. Report each as holds, breaks or not verified.

Rules:

- A check that also passes without your change proves nothing.
- An empty result is not success. Say how many items the check looked at.
- A skipped check is reported as skipped.
