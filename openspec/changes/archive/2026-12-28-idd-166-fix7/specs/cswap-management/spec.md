## MODIFIED Requirements

### Requirement: In-app interaction

The app SHALL run the selected executable directly in a dedicated interactive view, with user input, output, cancellation and completion handling. It SHALL NOT start a shell, save console contents or send automatic confirmations. Concurrent actions SHALL NOT replace an active interaction. A click on a link in the view SHALL open it in the browser of the user when it is an HTTPS address without a user name or password, and SHALL do nothing otherwise. No link SHALL open without a click.

#### Scenario: Complete an interactive task

- **WHEN** the fake CLI issues a prompt and then exits
- **THEN** the view allows the user to respond and the app refreshes the list once without exposing the response in logs

#### Scenario: Click a link in the interaction

- **WHEN** the user clicks a link that a command has printed
- **THEN** only a plain HTTPS address opens in the browser

##### Example: what a click opens

| Link | Opens |
| ---- | ----- |
| `https://example.org/` | yes |
| `http://example.org/` | no |
| `https://` | no |
| `https://user:secret@example.org` | no |
| `javascript:void(0)` | no |
| `file:///tmp/example` | no |
