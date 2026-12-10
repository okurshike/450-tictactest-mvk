# Umgebungskonzept TicTacTest

Auftrag 324-1. Hier steht, **welche** Umgebungen es gibt und **wie** ein Release durch sie läuft. **Was** geprüft
wird, bevor ein Release weiter darf, steht im [Testkonzept](testkonzept.md#9-quality-gates).

| Heute | Künftig |
| --- | --- |
| Devcontainer, lokale Web-Konsole | **dev** |
| EC2 + S3 in AWS (OpenTofu) | **staging** |
| Tag `v*` → Release → Deployment | Weg dev → staging |
| – | **prod** (Auftrag 324-2) |

## 1. Wozu mehrere Umgebungen?

**1. Was gehört zu unserer AWS-Umgebung?**

| Bestandteil | Bei uns |
| --- | --- |
| Infrastruktur | EC2 `t2.micro`, Elastic IP, Security Group, S3-Bucket, Tofu-State |
| Konfiguration | `config.js`, `/etc/tictactest.env`, systemd-Unit, nginx, GitHub Variables |
| Artefakt | Jar + Prüfsumme, Frontend-ZIP aus dem GitHub-Release |
| Daten | keine fachlichen; Logs im Journal |
| Personen | ich (Lab-Konto, SSH, GitHub), Pipeline (Secrets), Spielende (Browser) |

**2. Was hätte eine zweite Umgebung verhindert?** Dass Spielende den unsichtbaren Konsolentext (WebGL), das falsche
Frontend nach dem Rollback (`s3 sync`) und den Ausfall durch den kaputten Release `9.9.9` sehen.
**Nicht verhindert:** abgelaufene Credentials und die Lab-Sperre bei S3, sie treffen jede Umgebung gleich.

**3. Warum genügt lokal nicht?** Lokal fehlen nginx, S3, zwei Origins (CORS), Java 25 und das echte Release-Artefakt.
Viele Fehler entstehen erst im Zusammenspiel.

**4. Warum nicht direkt auf prod testen?** Fehler und Tests (z. B. Last) treffen sofort echte Spielende, und es entstehen
Testdaten auf prod.

**5. Wer arbeitet wo?** dev: Entwicklerin. staging: Pipeline, Tester, Product Owner, Beta-Tester – sie bemerken Fehler
dort. prod: Spielende und Betrieb – Fehler bemerken Smoke-Test, Betrieb oder im schlimmsten Fall die Spielenden.

**6. Was wird komplizierter?** Doppelte Infrastruktur und Kosten; verschiedene Versionen gleichzeitig; Verwechslungen
(falscher Bucket, Test auf prod); mehr Abläufe (Promotion, Hotfix).

**7. Genügt manchmal eine Umgebung?** Ja, bei Prototypen oder wenn ein Ausfall nichts kostet – wie bisher, als nur ich
gespielt habe.

**Die drei wichtigsten Gründe:** (1) Fehler treffen nicht zuerst die Spielenden, (2) das Release-Artefakt wird
prod-nah geprüft, (3) es gibt einen Ort für die Abnahme. Komplizierter wird: verschiedene Versionen gleichzeitig.

## 2. Umgebungsmatrix

**U** = umgesetzt bzw. in 324-2 geplant, **K** = nur konzeptionell.

| Kriterium | dev | staging | prod |
| --- | --- | --- | --- |
| Zweck | entwickeln, ausprobieren | Release prod-nah prüfen und abnehmen | Spielbetrieb |
| Wer benutzt sie? | Entwicklerin | Pipeline, Tester, PO, Beta-Tester (K) | Spielerinnen und Spieler |
| Wo läuft sie? | Devcontainer, lokal | AWS (bestehend) | AWS (neu) |
| Was wird deployt? | lokaler Build | Release-Artefakte | dieselben Release-Artefakte, nie neu gebaut |
| Auslöser Deployment | von Hand | Release (Tag `v*`) | manuelle Promotion nach Freigabe (U) |
| Debug, Log-Level | alles, Stacktraces | wie prod (U) | keine Stacktraces für Spielende (U) |
| Daten, Backup | Testdaten, dürfen weg (K) | nur künstliche Daten, dürfen weg (K) | echte Daten, tägliches Backup (K) |
| Zugriff | Entwicklerin: alles | Team: App, Logs, SSH von einer IP (U) | alle: App; Betrieb: Logs; Deploy nur via Pipeline (U/K) |
| Grösse | Laptop | `t2.micro` wie prod (U) | `t2.micro` (U) |
| Jederzeit abbaubar? | ja | ja, nach Abnahme (U) | nein, nur geplant (K) |
| Woran erkennbar? | `localhost` | Banner „STAGING“, `staging` im Namen (U, 324-2) | kein Banner, `prod` im Namen (U, 324-2) |
| *Konfiguration* | `config.js` im Repo | `config.js` aus OpenTofu, Environment `staging` (U) | `config.js` aus OpenTofu, Environment `prod` (U) |
| *Zugangsdaten Pipeline* | keine | Variables im Environment `staging`, AWS-Secrets gemeinsam (U) | Variables im Environment `prod`, nur nach Freigabe nutzbar (324-3) |

**Gleich auf staging und prod:** Artefakt (gleiche Prüfsumme), Amazon Linux 2023, Corretto 25, ttyd 1.7.7, nginx,
systemd-Unit (`-Xmx32m`, `--max-clients 10`), Netzwerk (Elastic IP, Port 80; Port 22 nur auf staging für eine IP). Alles aus derselben
Tofu-Vorlage.

**Darf sich unterscheiden:** URLs, Bucket, Instanz-ID, IP (Infrastruktur/Konfiguration), Umgebungsname und Banner
(Konfiguration), Secrets (Konfiguration), laufende Version (Promotion-Stand). **Nie** das Artefakt.

**Nicht aus Versehen auf prod testen:** Banner „STAGING“, Umgebungsname in allen Ressourcen, getrennte Secrets und
Tofu-States, Lasttests auf prod verboten.

## 3. Szenarien

### Szenario A – Normale Promotion

| Schritt | `main` | staging | prod |
| --- | --- | --- | --- |
| Ausgangslage | v1.2.0 + 3 Commits | v1.2.0 | v1.2.0 |
| Tag `v1.3.0`, automatisch nach staging (**E3**) | v1.3.0 | v1.3.0 | v1.2.0 |
| Abnahme bestanden, Freigabe (**E4**), Promotion | v1.3.0 | v1.3.0 | v1.3.0 |

- **Artefakt:** Assets des Release `v1.3.0`. Nicht neu bauen, sonst wäre die Abnahme auf staging wertlos.
- **Auslöser:** Push → CI; Tag → staging; manueller Knopf mit Freigabe → prod.
- **Entscheidungspunkte:** E1 Merge nach `main`, E2 Tag, E3 nach staging, E4 nach prod.

### Szenario B – Abgelehnter Release

| Schritt | `main` | staging | prod |
| --- | --- | --- | --- |
| `v1.3.0` (Backend) nach staging, fällt durch | v1.3.0 | v1.3.0 | v1.2.0 |
| `v1.4.0` (Frontend + Korrektur) nach staging, freigegeben | v1.4.0 | v1.4.0 | v1.2.0 |
| Promotion nach prod: **Backend und Frontend** | v1.4.0 | v1.4.0 | v1.4.0 |

Der Vergleich mit dem vorherigen Tag (1.3.0) würde nur das Frontend deployen, prod hätte dann ein 1.2.0-Backend.
Künftig wird mit der **Version verglichen, die in der Zielumgebung läuft** (`/version`, `version.txt`).

### Szenario C – Hotfix

prod: `v1.2.0` mit dringendem Fehler; staging: `v1.3.0` in Abnahme; `main`: unfertiges 1.4.0.

1. **Ausgangsstand:** Tag `v1.2.0`, Branch `hotfix/1.2.1`. Ein Fix auf `main` brächte das unfertige 1.4.0 und das nicht
   abgenommene 1.3.0 nach prod.
2. **Version:** `v1.2.1`, Tag auf dem Hotfix-Branch.
3. **Testort:** staging kurz auf 1.2.1 umbelegen (gewählt: prod-nah, keine Zusatzkosten; Nachteil: Abnahme von 1.3.0
   pausiert, danach 1.3.0 neu deployen) oder eigene Hotfix-Umgebung (staging bleibt, aber langsam und teuer).
4. **Zurück nach `main`:** PR `hotfix/1.2.1` → `main`. Vergessen → der Fehler kommt mit der nächsten Promotion zurück.
5. **In 1.3.0:** 1.3.0 darf ohne Fix **nicht** nach prod; stattdessen `v1.3.1` aus `main` mit Fix.
6. **Vermutungen** (prüfen in 324-3): Release-Workflow lehnt Tags ausserhalb `main` ab; Änderungserkennung nimmt den
   falschen Vorgänger; GitHub markiert 1.2.1 als „Latest“; CHANGELOG-Prüfung und Bump-PR erwarten `main`.

```mermaid
gitGraph
  commit tag: "v1.2.0"
  branch hotfix/1.2.1
  checkout main
  commit tag: "v1.3.0"
  commit id: "1.4.0 unfertig"
  checkout hotfix/1.2.1
  commit id: "Fix" tag: "v1.2.1"
  checkout main
  merge hotfix/1.2.1
  commit tag: "v1.3.1"
```

| Schritt | `main` | staging | prod |
| --- | --- | --- | --- |
| Ausgangslage | 1.3.0 + 1.4.0-Commits | v1.3.0 | v1.2.0 |
| `v1.2.1` auf staging geprüft, nach prod | unverändert | v1.2.1 | v1.2.1 |
| Fix nach `main`, staging zurück | + Fix | v1.3.0 | v1.2.1 |
| `v1.3.1` statt 1.3.0 befördert | v1.3.1 | v1.3.1 | v1.3.1 |

**Vorgehen verglichen:** GitFlow (`develop`, `release/*`, `hotfix/*`) trennt sauber, ist für eine Person aber zu
aufwendig. **Gewählt:** Trunk-based mit kurzen `hotfix/*`-Branches – passt zu Tag auf `main` und Branch-Schutz.

### Szenario D – Rollback oder Hotfix?

- **Rollback genügt,** wenn `v1.3.x` den Fehler nicht hat und keine Daten migriert wurden. **Hotfix nötig,** wenn der
  Fehler auch in 1.3.x steckt oder 1.4.0 etwas Wichtiges korrigiert (z. B. Sicherheit).
- **Schneller:** Rollback (ein Deploy-Lauf, ≈ 20 s). **Riskanter:** Hotfix (neuer, kaum geprüfter Code).
- **Technisch:** Promotion mit der alten Version: Jar per SSM, Frontend per `s3 sync` (mit `touch`), immer beides,
  danach Smoke-Test.
- **Mit Spielständen:** Hat 1.4.0 das Datenformat geändert, kann 1.3.x es evtl. nicht lesen → Backup und Rückmigration
  oder nur Hotfix. Deshalb Formate nur abwärtskompatibel ändern.

## 4. Unser Ablauf

### 4.1 Promotion-Ablauf

```mermaid
flowchart LR
  D[dev] -->|Push| CI[CI: Tests]
  CI --> E1{E1} -->|PR grün + Review| M[main]
  M --> E2{E2} -->|Tag vX.Y.Z| R[Release, Pre-release]
  R --> E3{E3} -->|automatisch| S[staging + Smoke + Abnahme]
  S --> E4{E4} -->|Freigabe| P[prod + Smoke]
  E4 -->|abgelehnt| X[als abgelehnt markiert]
```

Artefakt: Release-Assets, einmal gebaut. Bedingungen an E1–E4 (Tests, Abnahme): [Testkonzept, Kapitel 9](testkonzept.md#9-quality-gates).

### 4.2 Branching und Tagging

- Release-Tags `vX.Y.Z` auf `main`, nur über PR mit grüner CI.
- Hotfix: `hotfix/X.Y.Z` ab dem prod-Tag, Tag auf dem Hotfix-Branch, danach PR nach `main`.
- Sonst kurze Branches `feature/…`, `docs/…`, `chore/…`.

### 4.3 Hotfix-Weg

```mermaid
flowchart LR
  F[Fehler auf prod] --> B[hotfix/X.Y.Z ab prod-Tag]
  B --> T[Fix, CI grün, Tag]
  T --> S[staging prüfen]
  S --> P[Freigabe, prod]
  P --> M[PR nach main]
  M --> R[staging zurück]
```

### 4.4 Rollback

Promotion einer älteren Version, die schon auf prod lief und angenommen war – nie ein abgelehnter Release. Backend und
Frontend immer beide.

## 5. Zwei Umgebungen mit OpenTofu (324-2)

### 5.1 Ansatz

| | Modul + Verzeichnis pro Umgebung | Ein Root-Modul + `.tfvars` | Workspaces |
| --- | --- | --- | --- |
| State | pro Verzeichnis (`infra/envs/<env>/terraform.tfstate`) | ein State, ausser man gibt pro Aufruf `-state=…` mit | pro Workspace (`terraform.tfstate.d/<env>`) |
| `tofu destroy` in der falschen Umgebung | löscht nur, was im aktuellen Verzeichnis steht. Der Pfad (`envs/prod`) steht im Prompt, die Ressourcen heissen `tictactest-prod-…` | falsche `.tfvars` mit demselben State: `plan` will die andere Umgebung umbauen, `destroy` löscht, was im State steht, egal welche Datei | löscht die Umgebung des gerade gewählten Workspace, der ist nirgends sichtbar (`tofu workspace show`) |
| Bestehende Umgebung übernehmen | State nach `envs/staging` kopieren, `moved`-Blöcke für die neuen Adressen im Modul | kein Aufwand, State bleibt | `tofu workspace new -state=terraform.tfstate staging` |
| Unterschiede pro Umgebung | Argumente im Root-Modul, sichtbar im Code | Werte in der `.tfvars` | `terraform.workspace` im Code |

**Entscheid: Modul + Verzeichnis pro Umgebung.** Die Trennung ist eine Ordnergrenze: Was man ausführt, sieht man am
Pfad, und jeder State liegt in seinem eigenen Verzeichnis. Die Ressourcen stehen nur einmal in
`infra/modules/tictactest`, die Root-Module `infra/envs/staging` und `infra/envs/prod` sind je ein Modulaufruf.
Der Aufwand für die Übernahme (11 `moved`-Blöcke) ist einmalig.

**`prevent_destroy` nur für prod?** Geht mit keinem der drei Ansätze: `lifecycle` akzeptiert nur feste Werte, keine
Variablen. Im Modul gälte es für beide Umgebungen. Stattdessen setzt prod `protect = true`: EC2-Löschschutz
(`disable_api_termination`). Ein `tofu destroy` auf prod schlägt dann bei der Instanz fehl.

### 5.2 Bestehende Umgebung wird staging

1. State gesichert: `infra/terraform.tfstate.pre-324-2` (nicht im Repository).
2. `main.tf`, `frontend.tf`, `variables.tf`, `outputs.tf`, `templates/` mit `git mv` nach `infra/modules/tictactest`.
   Der Provider (Region, Tags) steht jetzt im Root-Modul der Umgebung.
3. State nach `infra/envs/staging/terraform.tfstate` kopiert. In `infra/envs/staging/main.tf` zeigen `moved`-Blöcke
   von den alten Adressen (`aws_instance.tictactest`) auf die neuen (`module.tictactest.aws_instance.tictactest`).
   `tofu state mv` hätte dasselbe getan, aber ohne Spur im Code.
4. `tofu init`, `tofu plan`.

**Namen und Tags:** Die Namen von Key Pair und Security Group kann AWS nicht ändern, ein neuer Name ersetzt sie, und
mit dem neuen Key Pair auch die Instanz. Darum behält staging seine alten Namen (`resource_name = "tictactest"`),
prod heisst `tictactest-prod`. Tags (`Name = tictactest-staging`, `Environment`, `Project`) ändert AWS ohne Neuerstellung,
die nehmen wir in Kauf. Der Bucket-Name bleibt, damit bleibt auch die Frontend-URL gleich.

**Ergebnis von `tofu plan`:** Alle 11 Ressourcen wurden über die `moved`-Blöcke erkannt, keine wird wegen ihrer
neuen Adresse im Modul gelöscht. Der erste Plan zeigte trotzdem *2 to add, 4 to change, 2 to destroy*:

| Ressource | Aktion | Warum |
| --- | --- | --- |
| `aws_instance` + `aws_eip_association` | ersetzen | **nicht wegen des Umbaus:** `data.aws_ami` (`most_recent`) liefert inzwischen ein neueres Amazon-Linux-Image, `ami` erzwingt eine neue Instanz |
| `aws_eip`, `aws_key_pair`, `aws_security_group`, `aws_s3_object.config` | in-place | neue Tags (`Environment`, `Project`, `Name = tictactest-staging`), `config.js` mit `environment`, SSH-Regel für die aktuelle IP |
| Bucket, Website, Policy, Public Access Block, `random_id` | nur verschoben | keine Änderung |

Eine neue Instanz wollen wir hier nicht (staging soll nicht neu aufgebaut werden, und eine neue Instanz hätte keine
deployte Version). Darum `lifecycle { ignore_changes = [ami] }`: Ein neues Image kommt nur noch gezielt mit
`tofu apply -replace=…`.

Zweiter Plan: **`0 to add, 5 to change, 0 to destroy`**. Geändert werden nur Tags (Instanz, Elastic IP, Key Pair,
Security Group), `config.js` und die SSH-Regel (neue eigene IP). Instanz-ID, Elastic IP und Bucket bleiben, damit
auch die URLs. Die Outputs `public_ip` und `ssh_command` entfallen, die Pipeline braucht sie nicht.

### 5.3 prod aufbauen und Isolation

```sh
cd infra/envs/prod
tofu init && tofu apply
cd ../../.. && sh scripts/github-aws-config.sh staging prod
```

Danach den aktuellen Release von Hand auf prod deployen (**Actions → Deploy**, Environment `prod`, oder die Befehle in
[deployment.md](deployment.md#deployment-von-hand) im Verzeichnis `infra/envs/prod`).

**Isolation:** `tofu destroy` und `tofu apply` in `infra/envs/staging`, während prod erreichbar bleibt.

| Schritt | Nachweis |
| --- | --- |
| `tofu destroy` in staging: nur die 11 Ressourcen von staging, prod kommt im Plan nicht vor | ![destroy-Plan staging](img/staging-destroy-plan.png) |
| staging gelöscht, Bucket samt Inhalt entfernt | ![destroy staging](img/staging-destroy.png) |
| `tofu apply` in staging: 11 neue Ressourcen, neue IP, neuer Bucket, neue Instanz-ID | ![apply staging](img/staging-apply.png) |
| prod meldet währenddessen alle 5 s `1.7.0` | ![prod bleibt erreichbar](img/isolation-prod.png) |

Der Grund ist der getrennte State: `infra/envs/staging` kennt die Ressourcen von prod gar nicht. Nach dem Neuaufbau
hat staging neue URLs. Darum `sh scripts/github-aws-config.sh staging` und die aktuelle Version neu deployen.

**Im Schulnetz:** Die Firewall (FortiGuard) blockiert neue, noch nicht eingestufte IPs wie die von prod. `curl` liefert
dann eine Blockseite statt der Version. Abhilfe: ein anderes Netz (Hotspot) oder die Prüfung per SSM auf der Instanz.

### 5.4 Unterschiede staging/prod (optional)

| Anforderung | Umsetzung |
| --- | --- |
| Kein SSH auf prod | `ssh_cidr` fehlt im prod-Root-Modul, die Security Group hat dann keine Regel für Port 22 |
| Banner „STAGING“ | `config.js` von OpenTofu enthält `environment`, `app.js` zeigt den Namen ausser auf prod. Gleiches Artefakt |
| prod nicht versehentlich löschbar | `protect = true` → EC2-Löschschutz |
| Frontend-Dateien wiederherstellbar | `protect = true` → Versionierung des prod-Buckets |
| Instanzgrösse pro Umgebung | Variable `instance_type` im Modul, im Root-Modul überschreibbar |
