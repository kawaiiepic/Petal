# Native Petal links

Supported public links on https://petal-backend.blossomvale.dev:
- /open/movie/550
- /open/show/1399
- /open/episode/1399/1/2
- /open/discord (returns to General settings; the original authenticated session must confirm the account)

Android and iOS have native link declarations. iOS Universal Links require the Associated Domains capability and an updated signing profile; CI falls back to custom-scheme-only when the installed profile lacks that entitlement. Android verified App Links require the SHA-256 fingerprint of the APK's actual signing certificate in PETAL_ANDROID_CERT_SHA256 on the Worker. Until verification is configured, the HTTPS landing page includes an Open Petal custom-scheme link and downloads. Desktop launch arguments accept the same links, but users must register the petal:// protocol with their desktop environment/installer; no automatic desktop protocol registration or single-instance forwarding is included. No credentials are included in these links. 
