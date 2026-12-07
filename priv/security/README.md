# Security data

## common_passwords.txt
Passwords of 12–72 characters (lower-cased, de-duplicated) taken from the NCSC
"100k most used passwords" list as published in SecLists
(`Passwords/Common-Credentials/100k-most-used-passwords-NCSC.txt`,
danielmiessler/SecLists commit `98f565d4`, 2026-12-04). Shorter entries are
omitted because the minimum password length is already 12.

Used by `Asthetix.Accounts.PasswordPolicy` (spec 03 §1). Refresh occasionally
by re-running the same filter on a newer list.
