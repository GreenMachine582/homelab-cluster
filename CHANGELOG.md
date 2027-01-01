# Changelog

## [1.1.0](https://github.com/GreenMachine582/homelab-cluster/compare/v1.0.0...v1.1.0) (2027-01-01)


### Features

* **monitoring:** add the encrypted heartbeat ping URL ([20d3fd0](https://github.com/GreenMachine582/homelab-cluster/commit/20d3fd042034ac9e73562162faccead153dfc481))
* **monitoring:** alert when the site goes silent ([ff8ebd0](https://github.com/GreenMachine582/homelab-cluster/commit/ff8ebd0dfbedfc6fc863c27f610e8d3fa113bcd8))

## 1.0.0 (2026-12-30)


### Features

* **authentik:** add the playground-users group ([2ba6f9c](https://github.com/GreenMachine582/homelab-cluster/commit/2ba6f9c2dfbdc2b14aaa7802e8ada519862250ae))
* **authentik:** an invite script that prints the public link ([a94006f](https://github.com/GreenMachine582/homelab-cluster/commit/a94006f5425c2aac7539503f3324addbddeb6b72))
* **authentik:** Authentik 2026.8.5 on auth.home, on the shared Postgres (M5) ([a689ea4](https://github.com/GreenMachine582/homelab-cluster/commit/a689ea40f344c5019d563f1c857f5b0b9a0178f2))
* **authentik:** authentik-secrets (SOPS) ([d144201](https://github.com/GreenMachine582/homelab-cluster/commit/d144201f2571bec3eb3720776cff1c6dad43484e))
* **authentik:** brand variables in brand.yaml; GreenTechHub login title ([f96bd89](https://github.com/GreenMachine582/homelab-cluster/commit/f96bd8985f13f02dd91a3568fac4ac4749979e06))
* **authentik:** config as code with blueprints (MFA, brand, admins, Grafana) ([3b75d6d](https://github.com/GreenMachine582/homelab-cluster/commit/3b75d6dc9e6a7928cd20c6ce9c0e0dfeb5c6afaf))
* **authentik:** default-deny network policy and PSA restricted (M5.5) ([5d7e154](https://github.com/GreenMachine582/homelab-cluster/commit/5d7e15498549c1fa50080b24ad92d870dd1284d3))
* **authentik:** deny admin logins on the public host ([e3133a9](https://github.com/GreenMachine582/homelab-cluster/commit/e3133a9415ef61b4128b4884e940e79d9d1a1101))
* **authentik:** GitHub, Google and Discord login, link-only with MFA ([e0c0380](https://github.com/GreenMachine582/homelab-cluster/commit/e0c0380c3e3907ef208e7f3452465392dd2a9a41))
* **authentik:** GreenTechHub brand with the greentechhub-ui logo ([2774f7d](https://github.com/GreenMachine582/homelab-cluster/commit/2774f7dd18aa061231307b2e696f3c4d7f9f17f8))
* **authentik:** hardening before public auth; security events to Discord (M5.5) ([e035514](https://github.com/GreenMachine582/homelab-cluster/commit/e03551463d1311ec835da1788426ef537df4ab4e))
* **authentik:** invite-only sign-up flow and a public brand (M5.5) ([112e128](https://github.com/GreenMachine582/homelab-cluster/commit/112e1285b3c15b120b56b12d600e744f0e94b007))
* **authentik:** public admin access page and a clearer admin refusal ([81d3b43](https://github.com/GreenMachine582/homelab-cluster/commit/81d3b43d18398d6369edb85d2e0ef0971de80ab6))
* **authentik:** public auth.green-tech-hub.com, user paths only (M5.5) ([05d18b5](https://github.com/GreenMachine582/homelab-cluster/commit/05d18b5fa1a8da3282886fcaa1d004387ebf459d))
* **authentik:** put the public whoami behind a login, for whoami-users ([ae4e64a](https://github.com/GreenMachine582/homelab-cluster/commit/ae4e64a43ca5f0223c2c9c5d92b505395f949d56))
* **authentik:** restart the worker on blueprint changes; Grafana access group ([eb4a72c](https://github.com/GreenMachine582/homelab-cluster/commit/eb4a72c5b9ff10670e9245e593cc23d7e536b103))
* **cert-manager:** install cert-manager v1.21.2 (M4) ([803ee1a](https://github.com/GreenMachine582/homelab-cluster/commit/803ee1a892de0c831c7e701d06ff9375792dc6af))
* **cert-manager:** Let's Encrypt ClusterIssuers with Cloudflare DNS-01 (M4) ([66c15f0](https://github.com/GreenMachine582/homelab-cluster/commit/66c15f0cd4f64f6b0ee5ea4af6859ec6a4cb79f0))
* **cilium:** Flux adopts the Ansible-installed Cilium release (M3) ([6657cb7](https://github.com/GreenMachine582/homelab-cluster/commit/6657cb7dc034c542700268ba14a879ded6a444c9))
* **cilium:** import Gateway API v1.6.1 CRDs; enable gatewayAPI and L2 announcements (M4) ([7b76360](https://github.com/GreenMachine582/homelab-cluster/commit/7b76360250cfc678cb45c03ffe1a04554356f330))
* **cilium:** LB-IPAM pool and L2 announcement policy on the site LAN (M4) ([010c96f](https://github.com/GreenMachine582/homelab-cluster/commit/010c96f39b40cb7a0bf0c6da334fbabdab410a44))
* **cloudflared:** default-deny network policy and PSA restricted (M5.5) ([c66b74e](https://github.com/GreenMachine582/homelab-cluster/commit/c66b74e5b5a8edb4bc080cb92b774a9778c861a9))
* **cloudflared:** locally managed homelab tunnel to the Gateway (M4) ([f42a119](https://github.com/GreenMachine582/homelab-cluster/commit/f42a11907d0be54523aafa8a5e5f784d78bd6a53))
* **flux-notifications:** give the patch reminder its own webhook secret ([8ecf9f4](https://github.com/GreenMachine582/homelab-cluster/commit/8ecf9f4c53a80e35152802306ab293ca4ee282b1))
* **flux-notifications:** monthly patching reminder to Discord ([e8dac69](https://github.com/GreenMachine582/homelab-cluster/commit/e8dac698bd5d4085f4a6dba4e65896c7be890d23))
* **flux-notifications:** patch reminder repeats daily until the month is done ([a0c4dde](https://github.com/GreenMachine582/homelab-cluster/commit/a0c4ddefc2b0f176cd79ce8fe8bdae322732d3ac))
* **flux-notifications:** remind when a secret is due to be replaced ([059a0e3](https://github.com/GreenMachine582/homelab-cluster/commit/059a0e3e53763c69be83de06d4fbd72e114ab109))
* **flux:** post deploy events to Discord ([57bf151](https://github.com/GreenMachine582/homelab-cluster/commit/57bf151982991df4640c1edba9517975427cb2fe))
* **gateway:** public listener with its own certificate; whoami as the test (M5.5) ([688ca4c](https://github.com/GreenMachine582/homelab-cluster/commit/688ca4c945d2088ae0c10681abadf7670d3705f4))
* **gateway:** shared Gateway with wildcard cert and HTTPS redirect (M4) ([fab4e56](https://github.com/GreenMachine582/homelab-cluster/commit/fab4e56d9a0e21ab046ba1bc4e3b533bd2d5cbb2))
* **gateway:** wildcard certificate from production Let's Encrypt (M4) ([38a670c](https://github.com/GreenMachine582/homelab-cluster/commit/38a670cff1dc556f313d2ebc03bb8d5b3588ee72))
* **gth-playground:** default-deny network policy and PSA restricted (M5.5) ([7c0454a](https://github.com/GreenMachine582/homelab-cluster/commit/7c0454a43105ecdc03632dd9e23767fe4fda67d5))
* **gth-playground:** playground on playground.home (M5) ([eaefe91](https://github.com/GreenMachine582/homelab-cluster/commit/eaefe916f3a72e7ede256daba60d6ad0860ce81a))
* **monitoring:** alert on node reboots, clock skew and containers stuck creating ([dcac2f9](https://github.com/GreenMachine582/homelab-cluster/commit/dcac2f97a1070e38aeaf6dd3eae935bdee49ffa9))
* **monitoring:** kube-prometheus-stack, Grafana via Authentik (M5 PR 6) ([d0f5e00](https://github.com/GreenMachine582/homelab-cluster/commit/d0f5e009a53c405811e925f7e973991ea5638d5d))
* **monitoring:** send Grafana straight to Authentik ([7612505](https://github.com/GreenMachine582/homelab-cluster/commit/7612505d46295cc34045e632ec867e25802ab867))
* **monitoring:** warn before the Cloudflare DNS token expires ([01109ea](https://github.com/GreenMachine582/homelab-cluster/commit/01109eab6ca4e39172d1a599543b7d814f982b9b))
* **monitoring:** warn when a certificate is late to renew ([93e60e9](https://github.com/GreenMachine582/homelab-cluster/commit/93e60e93577ccfab69419fd2e0b075b0fdfa6719))
* **postgres:** copy daily dumps to the backup drive on rpi-02 (M4) ([b478dd2](https://github.com/GreenMachine582/homelab-cluster/commit/b478dd2605da1fa32bd926c9b833be50e6778f5c))
* **postgres:** default-deny network policy; only Authentik and its jobs connect (M5.5) ([c377b0d](https://github.com/GreenMachine582/homelab-cluster/commit/c377b0d2464effa58f913580d4f0992e5d48be30))
* **postgres:** shared Postgres 18 on rpi-03 with daily dumps (M5) ([87e63c6](https://github.com/GreenMachine582/homelab-cluster/commit/87e63c64b1e803508bad372522a6e20b7fb566a7))
* **postgres:** superuser and app password secrets (SOPS) ([4ac7ad4](https://github.com/GreenMachine582/homelab-cluster/commit/4ac7ad4c615a3bcc65256695529b88072b2c2335))
* **scripts:** replace the cloudflared tunnel with its DNS moved last ([8a10995](https://github.com/GreenMachine582/homelab-cluster/commit/8a109958e3ac39a7004e65e48ea7031c2b4e948d))
* **scripts:** replace the login, database, Grafana and webhook secrets ([e021f47](https://github.com/GreenMachine582/homelab-cluster/commit/e021f479d1fbd74d1e735bacc5c035623ab90b5a))
* **scripts:** set akadmin's password on rotation, and print full recovery links ([889f410](https://github.com/GreenMachine582/homelab-cluster/commit/889f41007ee294c026cf46816703f4ae870db182))
* **scripts:** sops-secret.sh makes an encrypted Secret in one command ([40f3a2e](https://github.com/GreenMachine582/homelab-cluster/commit/40f3a2ecc9c3db9047b9da594151dddb2007d5b9))
* **scripts:** test and encrypt a new Cloudflare token in one step ([4869f2f](https://github.com/GreenMachine582/homelab-cluster/commit/4869f2f3218133008b8e0c02e3a3077b15546f23))
* **storage:** infrastructure-configs Kustomization and local-nvme StorageClass (M4) ([e505cc7](https://github.com/GreenMachine582/homelab-cluster/commit/e505cc771d6c2d37ecaed0b4fc1547342a8010dd))
* **whoami:** test app behind the Gateway (M4) ([daac1b3](https://github.com/GreenMachine582/homelab-cluster/commit/daac1b368ffaa92565ee1408a087d3ed8e9adafb))


### Bug Fixes

* **authentik:** bind the reputation policy by the flow's binding id ([e305d16](https://github.com/GreenMachine582/homelab-cluster/commit/e305d16c436281656216d27cebe6b06d1c3ba274))
* **authentik:** give the Grafana provider its grant types ([54412e0](https://github.com/GreenMachine582/homelab-cluster/commit/54412e03167d021ce94c5e48d267c5747481526e))
* **authentik:** negate the reputation binding so the login flow applies ([3961285](https://github.com/GreenMachine582/homelab-cluster/commit/396128500b817e17629838bd46c20f5a227b13e5))
* **authentik:** post admin logins to Discord, not other users' social logins ([39c9fa3](https://github.com/GreenMachine582/homelab-cluster/commit/39c9fa380874ec7ec76b46e3763e9847e80f495e))
* **authentik:** restate user_fields so the hardening blueprint validates ([a855590](https://github.com/GreenMachine582/homelab-cluster/commit/a85559074793d94d0ed7c3a848c1eaa7057672b8))
* **authentik:** say why an admin login is denied on the public host ([963dd8d](https://github.com/GreenMachine582/homelab-cluster/commit/963dd8d53b3e0169e0866b4b764cba326cbc82c0))
* **authentik:** say why an invitation is refused ([a66311b](https://github.com/GreenMachine582/homelab-cluster/commit/a66311b47711e950dede56bddc12a203bd258f37))
* **authentik:** send admins to the private whoami, not the public one ([578f2e5](https://github.com/GreenMachine582/homelab-cluster/commit/578f2e5bbf40aab683a30b0054518dbf146d2c03))
* **authentik:** set the base URL so an empty database can start ([4f6bdad](https://github.com/GreenMachine582/homelab-cluster/commit/4f6bdad8b1f288b36f1bf689bbf8d3e33ab1897c))
* **authentik:** stop chaining blueprints, so hardening and enrollment apply ([cd78250](https://github.com/GreenMachine582/homelab-cluster/commit/cd78250ce55da63ed338f2b87de4c87b993c86f8))
* **authentik:** stop mfa and sources resetting the login title ([ae29a99](https://github.com/GreenMachine582/homelab-cluster/commit/ae29a999b196068daf04dedfa13eebc4c66f55bd))
* **authentik:** stop the old worker before starting the new one ([08b7098](https://github.com/GreenMachine582/homelab-cluster/commit/08b70989b16e1ef90c7b9b20eb6fe6fce4d60e23))
* **cilium:** always create the cilium GatewayClass ([7fb360f](https://github.com/GreenMachine582/homelab-cluster/commit/7fb360f560ae93c23965784daf5ed28a9f03cae8))
* **cilium:** announce LoadBalancer IPs from rpi-03 only ([dd01491](https://github.com/GreenMachine582/homelab-cluster/commit/dd01491920202f7cab8b1a1af224774f480ab918))
* **cilium:** L7 proxy off on the Pi 4s, so their pods get networking ([e3f7921](https://github.com/GreenMachine582/homelab-cluster/commit/e3f7921d9c02f73cfa82100ea81cf7ff7330242d))
* **cloudflared:** 2026.10.4 for the CA and metrics debug fixes ([90ccd1c](https://github.com/GreenMachine582/homelab-cluster/commit/90ccd1cfb84a2340e0677922e52568c3c2a4f29f))
* **cloudflared:** allow the tunnel's backends, or the Gateway answers 403 (M5.5) ([b53c44e](https://github.com/GreenMachine582/homelab-cluster/commit/b53c44e6f78a577f421a2c4abb278d1aee0807c2))
* **cloudflared:** HTTP/2 transport, liveness on /healthcheck, one replica ([4e1af7d](https://github.com/GreenMachine582/homelab-cluster/commit/4e1af7d8733a12160e650a2e86d22871b0bc380e))
* **cloudflared:** take whoami off the tunnel until it's hardened (M5.5) ([e0439ff](https://github.com/GreenMachine582/homelab-cluster/commit/e0439ff50fa76725994212cd3b17da736ac389e7))
* **flux-notifications:** suppress Discord mentions in the patch reminder ([6397520](https://github.com/GreenMachine582/homelab-cluster/commit/639752085851d194f3e637edfa481a4185ccd654))
* **flux:** block remote kustomize bases in kustomize-controller ([9f62a56](https://github.com/GreenMachine582/homelab-cluster/commit/9f62a563cea037670a0e5dd81676a3ad4d1c2913))
* **monitoring:** NodeRebooted ignores boot-time moves under a minute ([5e9f26a](https://github.com/GreenMachine582/homelab-cluster/commit/5e9f26a1d314a2139edd071d5dee780566ddb119))
* **secrets:** set the patch reminder's #deploys webhook ([daba13f](https://github.com/GreenMachine582/homelab-cluster/commit/daba13f24810e96631ebcdb6be6fc22a9191914f))


### Performance

* **postgres:** raise CPU to 1 core after M5 throttling ([f68e202](https://github.com/GreenMachine582/homelab-cluster/commit/f68e202ac91c422b6817b022fa5caa0d1ece0140))


### Build

* **cloudflared:** 2026.10.7 -&gt; 2026.12.2 ([d80fd45](https://github.com/GreenMachine582/homelab-cluster/commit/d80fd45bd255685cbc1106f054d84fc8c15fb13d))
* **deps:** update helm release kube-prometheus-stack to v96.11.0 ([622c627](https://github.com/GreenMachine582/homelab-cluster/commit/622c627596767c84bdad04caa837f47ef907bcd7))
* **deps:** update postgres:18.7-trixie docker digest to 6ffe8a1 ([13a628c](https://github.com/GreenMachine582/homelab-cluster/commit/13a628c6a593a0ce1d2713eb0ffc756e2172f471))
* **gth-playground:** pin release 0.20.0 instead of a dev build ([130f6d2](https://github.com/GreenMachine582/homelab-cluster/commit/130f6d2e558a2852cd98a62a644c53b8c1705ae0))


### Reverts

* **cilium:** back to 1.20.1, 1.20.2+ needs kernel BTF ([a1c93f6](https://github.com/GreenMachine582/homelab-cluster/commit/a1c93f64efc14ef465556ee51fdc7222cd245855))
