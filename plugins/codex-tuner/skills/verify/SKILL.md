---
name: verify
description: Verify an agreed outcome against the actual behaviour, including UI, persistence, recovery and cross-repository changes. Use during implementation or for a standalone verification request.
---

# Verify

Read the acceptance criteria. Follow [acceptance evidence](../../references/verification.md) to choose and run a decisive check for each. Reuse earlier results only when their inputs still match.

Record the candidate, environment and observation for each criterion in the existing verification record. Distinguish a passing assertion, an observed runtime result and an outstanding human decision. For a verification-only request, return the results and reproducible failures to the owner. During a run, fix authorized defects and recheck the affected criteria before handing the evidence to review.
