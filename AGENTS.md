# Configuration maintenance

Keep the working tree focused on the current design. When a change replaces
an approach, remove its obsolete code, imports, packages, services, tests and
documentation in the same change. Search for remaining references and test
the replacement. Keep useful explanations and examples from upstream generators.

Use Git history for previous approaches. Avoid commented-out alternatives,
unused fallbacks and speculative integrations. Check existing installations
and document any required migration before removing a supported interface.

Prefer upstream NixOS and Home Manager options and ordinary module imports.
Use module overrides for test fixtures where possible. When an integration
depends on an upstream implementation detail, explain why and test it.

## Role changes

Compare Enterprise, Specialized, Privileged and Server side by side using
the [security matrix](SECURITY.md#policies). Keep it and the
[profile checks](tests/default.nix) in step with the implemented behaviour.
Test the final merged settings against independent expectations. Distinguish
an overridable default from a restriction the system must enforce.

## Desktop review

After deploying a desktop milestone to a lab, leave its VM console open for
review. Reuse an existing console and preserve the user's login session.
