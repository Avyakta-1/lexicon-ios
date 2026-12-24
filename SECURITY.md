# Security & Privacy Policy

## Privacy Guarantee

Lexicon is engineered to keep all user activity strictly on-device:

- **No network requests** for dictionary search, entry lookup, learning modes, or pronunciation.
- **No tracking, ads, or analytics SDKs.**
- **No accounts, logins, or cloud syncing.**
- **Local storage only:** Favourites, collections, personal notes, history, and spaced repetition progress live inside `Application Support/Lexicon/user_data.sqlite` on the user's device.
- **Apple Privacy Manifest:** See [Lexicon/Resources/PrivacyInfo.xcprivacy](Lexicon/Resources/PrivacyInfo.xcprivacy) (`NSPrivacyTracking = false`, zero collected data types).

## Supported Versions

| Version | Supported |
| --- | :---: |
| `1.0.x` | ✅ |

## Reporting a Vulnerability

If you discover a security or privacy issue (for example, an unintended data leak, SQL injection risk, or unsafe handling of exported files/database inputs):

1. Please **do not** open a public issue with exploit details.
2. Use GitHub's **Private Vulnerability Reporting** under the repository's **Security** tab (or contact the maintainer via GitHub profile).
3. Include a clear description, affected file(s), and reproduction steps.

We aim to acknowledge reports promptly and release a fix as soon as verified.
