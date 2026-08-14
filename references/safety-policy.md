# Safety policy

## Tier definitions

### Tier 1 — low-risk after confirmation

Limit Tier 1 to disposable files inside a narrowly identified temporary or crash-dump location. Examples:

- contents of `%LOCALAPPDATA%\Temp`;
- contents of `C:\Windows\Temp` that are not locked;
- per-user `AppData\Local\CrashDumps` files.

Still require explicit approval. Skip locked files and preserve the root directory. If the path identity is uncertain, classify as Tier 2.

### Tier 2 — investigate and offer choices

Examples include:

- browser caches, shader caches, application caches, and package-manager caches;
- Recycle Bin contents;
- Windows Update, Delivery Optimization, installer, servicing, and diagnostic data;
- memory dumps and old logs;
- virtual-machine images, container data, model caches, build outputs, dependency stores, and application data that can be regenerated;
- old installers or archives whose ownership and need can be established.

Confirm the owner, recency, supported cleanup method, regeneration cost, and side effects. Prefer the owning application's cleanup command. Raw deletion is allowed only for a narrowly validated cache root or specific file that passes the plan validator.

### Tier 3 — report only

Do not place Tier 3 in an executable plan. Examples include:

- `Windows`, `Program Files`, `Program Files (x86)`, `ProgramData`, `System Volume Information`, recovery partitions, boot files, registry hives, driver stores, WinSxS, page files, swap files, and hibernation files;
- user profile roots and user libraries such as Desktop, Documents, Downloads, Pictures, Music, Videos, Saved Games, and cloud-sync roots;
- source repositories, databases, mail stores, chat history, credentials, browser profiles, virtual disks, and unknown large files;
- anything requiring uninstalling software, changing hibernation, deleting restore points, modifying system protection, or disabling a Windows feature.

Offer supported settings or application-native alternatives, but do not delete directly.

## Path rules

- Accept absolute local filesystem paths only.
- Reject `*`, `?`, `[`, and `]` in cleanup targets.
- Canonicalize the target and allowed root before comparison.
- Require every target to be strictly below the allowed root; never accept the root itself.
- For `clear_directory_contents`, preserve the named root and delete only its children.
- For `delete_file`, require a single existing leaf file.
- Revalidate immediately before execution to reduce junction, symlink, and stale-plan risk.
- Reject reparse-point cleanup roots. Do not traverse junctions or symbolic links during size estimation or deletion.

## Approval rules

- Approval must enumerate each path and action.
- A plan ID binds the canonical target list, actions, tiers, and allowed root.
- Any path or action change requires a new plan and new confirmation.
- Tier 1 and Tier 2 are never mixed silently; show them separately in the report.
- A user can stop after any stage without running cleanup.

## Execution and logging

- Default every execution command to dry-run behavior.
- Require both `-Execute` and the confirmed `plan_id`.
- Log an entry for every attempted target and child item.
- Continue past locked cache files, but surface failures in the report.
- Never conceal partial success.
- Compare free space before and after as an observation, not as proof that every deletion succeeded.
