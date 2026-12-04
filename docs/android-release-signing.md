# Android release signing

GitHub stable and preview releases use the same Android signing key. The workflow signs APKs built on pushes to `main` before uploading them. Pull requests and manual workflow dispatches build test APKs signed with a debug key; those APKs are not published as GitHub releases.

Configure these GitHub Actions settings:

| Setting | Type | Value |
| --- | --- | --- |
| `PETAL_ANDROID_KEYSTORE_BASE64` | Secret | Base64 of the PKCS#12 release keystore |
| `PETAL_ANDROID_KEYSTORE_PASSWORD` | Secret | Keystore password (also used for the private key) |
| `PETAL_ANDROID_KEY_ALIAS` | Variable | Alias of the signing key in the keystore |

Keep encrypted backups of both the keystore and its password outside GitHub. Recover the existing key from backup if the CI credentials are lost; creating a replacement key would prevent normal in-place upgrades. The signing certificate's SHA-256 fingerprint is public and can be used for Android App Links (see [App Links](app-links.md)).

For a local signed release, set `PETAL_ANDROID_KEYSTORE_PATH` to the absolute path of the PKCS#12 keystore, `PETAL_ANDROID_KEYSTORE_PASSWORD` to the password, and `PETAL_ANDROID_KEY_ALIAS` to the alias before running `flutter build apk --release`. With all three unset, local release-mode builds use the debug key.

## Transition from older GitHub APKs

Older GitHub APKs used runner-generated debug keys. Android will not install the first persistently signed APK as an update over those builds. Back up anything you need first: uninstalling removes local app data, including downloads. After that one-time reinstall, future APKs using the same release key can update in place.
