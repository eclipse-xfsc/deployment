# Additional OpenBao ACL rules

Set `openbao.resourceProvisioner.additionalPolicyRules` to a list of objects with `path` and `capabilities`. The pre-install/pre-upgrade job appends these rules to its generated resource policy before writing it. Existing tokens attached to that policy inherit the changes. Removing rules from values removes them on the next successful provisioning run. The ESO reader policy is unchanged.

The ocm-wstack values include cross-tenant read/list/sign permissions. `+` matches a single path segment; `*` is a trailing glob, not a suffix matcher. `*-tenant` cannot restrict tenant names. Use explicit tenant paths if other matching mounts must be excluded. These rules do not grant engine creation or key creation outside the existing prefix. The central bootstrap identity must be authorized to write the resource policy.
