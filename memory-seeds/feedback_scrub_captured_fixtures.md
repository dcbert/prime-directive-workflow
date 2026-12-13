---
name: feedback-scrub-captured-fixtures
description: "Scrub wallet addresses, MACs, serials and other identifiers from captured data before it becomes a test fixture"
metadata:
  type: feedback
---

Replies captured from real devices, pools, APIs or logs often carry private identifiers: wallet addresses in pool users, MAC addresses, serial numbers, hostnames, emails, internal IPs. Replace them with placeholders that keep the same shape before the file is staged.

**Why:** fixtures land in the repo history; on a public repo they cannot be taken back without a rewrite.

**How to apply:** scrub right after capture, then generate any expected output from the scrubbed files so tests still match. Use `example` in placeholder values so the `pre-commit` hook lets them through; list real public values (donation addresses, test vectors) in `.scrub-allow`.
