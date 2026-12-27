## 1. Saving

- [x] 1.1 Deliver "The import is applied completely or not at all" and "Changes are previewed before anything is applied"; verification: `OrcaImportModelTests` cover "terminal file stays behind" with the kept file, and "linked files are left alone" passes through the check on the copy
- [x] 1.2 Deliver "Terminal appearance is saved across launches" and "Project folders are kept in an ordered list"; verification: `TerminalConfigTests` and `ProjectListTests` check that a saved file is replaced as a whole

## 2. Reading Orca

- [x] 2.1 Deliver "The claude command is imported without a shell"; verification: `OrcaImportModelTests` check that only a file can be the program for `claude`
