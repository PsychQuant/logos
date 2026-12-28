## MODIFIED Requirements

### Requirement: The shared bare Keychain entry is never mutated

Each package target, including LogosBar and LogosUsage, SHALL NOT directly write, delete or replace the bare `Claude Code-credentials` entry through Keychain APIs, security(1) or custom credential handling. All existing Logos account operations, usage refreshes and migrations SHALL leave the entry untouched. Only the distinct, explicitly activated shared-login action in LogosBar SHALL be allowed to request a login change from the external cswap program, which owns all credential handling. The bare entry belongs to the user's plain-terminal `claude login` and mutating it risks a login-keychain cascade. Within the Logos app, any read of the bare entry SHALL be limited to an explicit user-initiated migration check or a read-only plan usage lookup for the system-default account that reuses `~/.claude`. The Logos usage window SHALL NOT read the bare entry for isolated accounts. These reads are read-only and SHALL NOT relax the mutation ban above. No other part of the package SHALL read the bare entry directly.

#### Scenario: Plain-terminal claude is unaffected

- **WHEN** any original Logos account operation (add, window switch, remove, migrate) completes
- **THEN** the bare `Claude Code-credentials` entry is byte-identical to its pre-operation value
- **AND** a `claude` invocation run outside Logos continues to authenticate

#### Scenario: Usage refresh leaves the bare entry untouched

- **WHEN** a usage refresh completes in the Logos usage window
- **THEN** the bare `Claude Code-credentials` entry is byte-identical to its pre-refresh value

#### Scenario: Usage window reads bare only for the system-default account

- **WHEN** the Logos usage window refreshes
- **THEN** the system-default account's row resolves credentials via the bare `Claude Code-credentials` service name, read-only
- **AND** every isolated (convention) account's row resolves credentials via its hash-suffixed per-directory service name
- **AND** no Keychain read performs an add, update, or delete on any entry

##### Example: service name per usage row

| Account kind | Config dir | Keychain service (read-only) |
| ------------ | ---------- | ---------------------------- |
| system-default (Main) | ~/.claude | Claude Code-credentials |
| isolated (work) | ~/.logos/accounts/work/.claude | Claude Code-credentials-<first 8 hex of sha256(path)> |

#### Scenario: Shared login delegates credential handling to cswap

- **WHEN** the user explicitly switches the shared login in the panel
- **THEN** only the external cswap process is asked to change the default login
- **AND** the switcher does not read credential material, change the Logos registry, or update window selections

### Requirement: The switcher restricts external commands to cswap

LogosBar SHALL invoke a resolved local cswap executable directly with discrete arguments. By itself, for the panel and for checks before and after an operation, it SHALL use only list --json, config list --json, auto --once --dry-run --json, and switch N --json with a verified positive integer N. Every other command SHALL be one the user chose and started in the management window, where it runs visibly (`cswap-management`). It SHALL use the real user's home and exclude inherited Claude profile, credential and routing overrides. It SHALL NOT import Security, invoke a shell, access Keychain APIs, read credential files, use a live LogosUsage credential or network client, or store raw command output or account identities in logs. The credential-free source audit SHALL include LogosBar. These restrictions SHALL preserve the original LogoSwitch launcher and read-only LogosUsage audit rules.

#### Scenario: A custom profile is inherited

- **WHEN** the parent sets CLAUDE_CONFIG_DIR, CLAUDE_SECURESTORAGE_CONFIG_DIR, ANTHROPIC_BASE_URL or an authentication override
- **THEN** the cswap child receives none of those overrides and the user's home is unchanged

#### Scenario: Untrusted display text

- **WHEN** an alias or organization label includes shell metacharacters and the selected account number is 7
- **THEN** only the three separate arguments switch, 7 and --json are passed to the resolved executable for the change
- **AND** account labels and emails do not enter the command arguments or logs

#### Scenario: Source audit has a failing control

- **WHEN** the package red-line tests check a synthetic direct credential access under LogosBar
- **THEN** the check fails for that fixture and passes for the real credential-free switcher sources
