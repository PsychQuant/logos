## MODIFIED Requirements

### Requirement: A Logos that a test starts leaves the shared login alone

A Logos that is started with `--settings-directory` SHALL NOT look for the `cswap` of the user, SHALL have no menu bar icon and no shortcut, and SHALL NOT look for the standalone app. Its panel SHALL then behave as without `cswap`. With `--cswap` and the absolute path of a program that is called `cswap` besides, it SHALL use that program instead, with the icon and the shortcut, so that the panel can be tried without changing a login. Logos runs that program as it runs `cswap` and cannot tell what it does: whoever starts Logos with it SHALL give a stand-in that changes no login. It SHALL NOT look for the standalone app then either. `--cswap` SHALL have no effect without `--settings-directory`.

#### Scenario: Trying the panel

- **WHEN** Logos is started with a settings folder of its own
- **THEN** it does not find the `cswap` of the user, and runs at most the stand-in that it was given

##### Example: what a start uses

| Arguments | cswap | Icon and shortcut |
| --------- | ----- | ----------------- |
| none | the one of the user | yes |
| `--cswap /fixture/cswap` | the one of the user | yes |
| `--settings-directory /tmp/try` | none | no |
| `--settings-directory /tmp/try --cswap /fixture/cswap` | `/fixture/cswap` | yes |
| `--settings-directory /tmp/try --cswap cswap` | none | no |
| `--settings-directory /tmp/try --cswap /fixture/other` | none | no |
