# Deployment

TicTacTest läuft in AWS (Learner Lab, `us-east-1`). OpenTofu (`infra/`) stellt bereit, **wohin und wie**
deployt wird. **Welche Version** läuft, entscheidet das Deployment. Ein neuer Release braucht weder
`tofu apply` noch eine neue Instanz.

```text
Browser ──> S3 Static Website (index.html, app.js, style.css, version.txt, config.js*)
   │            * config.js schreibt OpenTofu, mit der festen Adresse der Instanz
   └── iframe / fetch ──> Elastic IP :80 ── nginx ──┬── /         ──> ttyd (nur lo:7681) ──> java -jar tictactoe-X.Y.Z.jar
                                                    └── /version  ──> /opt/tictactest/version.txt
```

## Was OpenTofu bereitstellt

| Datei | Inhalt |
| --- | --- |
| `main.tf` | EC2-Instanz (Amazon Linux 2023), Security Group, Key Pair, Elastic IP, `LabInstanceProfile` |
| `frontend.tf` | S3-Bucket als Static Website, öffentlicher Lesezugriff, `config.js` |
| `templates/user_data.sh.tftpl` | Einrichtung beim ersten Start: Corretto 25, nginx, ttyd (feste Version + Prüfsumme), Benutzer `tictactest`, systemd-Unit, nginx-Konfiguration |
| `variables.tf`, `outputs.tf` | Variablen und Outputs für Benutzer und Pipeline |

### Offene Ports

| Port | Quelle | Grund |
| --- | --- | --- |
| 80 | `0.0.0.0/0` | nginx: Webkonsole und Versionsabfrage. Spielende kommen von überall. |
| 22 | nur `ssh_cidr` (eigene IP) | Fehlersuche per SSH. Deployt wird über SSM, dafür braucht es keinen offenen Port. |
| 7681 | — | ttyd lauscht nur auf `lo`. Nur nginx erreicht es. |

### Wie das JAR auf die Instanz kommt

Die Instanz lädt das JAR **direkt vom GitHub-Release** und prüft die SHA-256-Prüfsumme
(`/usr/local/bin/tictactest-fetch`, läuft als `ExecStartPre` vor jedem Start).

- Das Repository ist öffentlich, es braucht also keine Zugangsdaten. Bei einem privaten Repository müsste ein
  Token auf die Instanz, dann wäre ein privater S3-Bucket mit Zugriff über das Instance Profile besser.
- Die Version steht in `/etc/tictactest.env` (`VERSION=1.3.0`). Die Datei liegt auf der Platte der Instanz und
  überlebt einen Neustart. Darum startet nach einem Neustart dieselbe Version.
- Versionswechsel = `/etc/tictactest.env` ändern und den Dienst neu starten. Das JAR wird beim Start geladen,
  falls es noch fehlt. Keine neue Instanz, kein `tofu apply`.
- Die Version steht bewusst **nicht** in `user_data`. Sonst würde jeder Release `user_data` ändern, und wegen
  `user_data_replace_on_change = true` würde OpenTofu die Instanz neu erstellen.

### Was im öffentlichen Bucket nie landen darf

Alles im Frontend-Bucket kann jede Person lesen. Deshalb nie: `*.tfstate`, `*.tfvars`, Schlüssel, AWS-Zugangsdaten,
`.env`-Dateien. Nur die statischen Dateien aus dem Release und `config.js` (enthält nur öffentliche URLs).

### Outputs

| Output | Verwendung | Vertraulich? |
| --- | --- | --- |
| `frontend_url` | Hier spielt man | nein |
| `console_url`, `version_url` | Webkonsole, Versionsprüfung nach dem Deployment | nein |
| `instance_id` | Ziel für `aws ssm send-command` | nein (ohne Zugangsdaten nutzlos) |
| `frontend_bucket` | Ziel für `aws s3 sync` | nein |
| `public_ip`, `ssh_command` | Fehlersuche | nein |

Vertraulich sind die AWS-Zugangsdaten und der private SSH-Schlüssel. Sie sind kein Output und nie im Repository.

## Infrastruktur aufbauen

Voraussetzung: Learner Lab gestartet, unter **AWS Details → AWS CLI** die Zugangsdaten nach
`~/.aws/credentials` kopiert (laufen mit der Session ab).

```sh
cd infra/envs/staging   # bzw. infra/envs/prod
tofu init
tofu validate
ip=$(curl -s https://checkip.amazonaws.com)
tofu plan  -var "ssh_cidr=$ip/32"   # prod: ohne -var, dort ist SSH zu
tofu apply -var "ssh_cidr=$ip/32"
tofu output
```

Die Einrichtung (`user_data`) dauert nach dem `apply` noch 1–2 Minuten. Kontrolle per SSH:
`sudo cloud-init status --wait`, Log in `/var/log/cloud-init-output.log`.

![SSH auf die Instanz: cloud-init ist fertig, nginx läuft](img/server-set-up.png)

## Deployment von Hand

```sh
cd infra/envs/staging   # bzw. infra/envs/prod
INSTANCE=$(tofu output -raw instance_id)
BUCKET=$(tofu output -raw frontend_bucket)
VERSION_URL=$(tofu output -raw version_url)
V=1.3.0
```

**Backend** (über SSM, ohne SSH):

```sh
aws ssm send-command --instance-ids "$INSTANCE" --document-name AWS-RunShellScript \
  --parameters "commands=[\"echo VERSION=$V > /etc/tictactest.env\",\"systemctl restart tictactest\"]" \
  --query Command.CommandId --output text
curl -s "$VERSION_URL"          # muss $V zeigen
```

Alternative per SSH: `ssh ec2-user@<ip> "echo VERSION=$V | sudo tee /etc/tictactest.env && sudo systemctl restart tictactest"`

**Frontend** (aus dem Release-ZIP, `config.js` von OpenTofu bleibt):

```sh
rm -rf /tmp/frontend && mkdir /tmp/frontend && cd /tmp/frontend
curl -fsSLO "https://github.com/okurshike/450-tictactest-mvk/releases/download/v$V/tictactest-frontend-$V.zip"
unzip -q "tictactest-frontend-$V.zip" && rm "tictactest-frontend-$V.zip"
find . -type f -exec touch {} +   # sonst überspringt sync gleich grosse, ältere Dateien (Rollback)
aws s3 sync . "s3://$BUCKET" --delete --exclude config.js
curl -s "http://$BUCKET.s3-website-us-east-1.amazonaws.com/version.txt"   # muss $V zeigen
```

`--delete` entfernt Dateien, die es im neuen Release nicht mehr gibt. `--exclude config.js` schützt die Datei von
OpenTofu: Ausgeschlossene Dateien werden weder hochgeladen noch gelöscht.

### SSM oder SSH für GitHub Actions?

| | SSM (`aws ssm send-command`) | SSH |
| --- | --- | --- |
| Zugangsdaten in GitHub | nur AWS-Zugangsdaten, die es für S3 sowieso braucht | zusätzlich ein privater SSH-Schlüssel |
| Offener Port | keiner | 22 müsste für GitHub-Runner offen sein (wechselnde IPs) |
| Voraussetzung | SSM-Agent (in Amazon Linux enthalten) + Instance Profile mit SSM-Rechten | nichts weiter |
| Nachteil | Befehl läuft asynchron, Ergebnis muss man abfragen | Port 22 weltweit offen = Angriffsfläche |

## Nachweis: zwei Releases von Hand

| Schritt | Ergebnis |
| --- | --- |
| `tofu apply` | ![Outputs nach tofu apply](img/tofu-apply.png) |
| Release A (`v1.3.0`) deployt | ![Frontend mit Backend 1.3.0 / Frontend 1.3.0](img/release-a.png) |
| Release B (`v1.4.0`, sichtbare Änderung im Frontend) deployt | ![Frontend mit blauem Hintergrund, Backend 1.4.0 / Frontend 1.4.0](img/release-b.png) |
| `tofu plan` nach Release B | ![tofu plan: No changes](img/no-changes.png) Das Deployment ändert nur Inhalte (Version auf der Instanz, Dateien im Bucket), nicht die Infrastruktur. |

## Robustheit (Experimente)

| Experiment | Erwartung | Ergebnis |
| --- | --- | --- |
| Learner-Lab-Session beenden, neue starten | Instanz startet neu, Elastic IP bleibt, systemd startet ttyd mit der Version aus `/etc/tictactest.env` | Direkt nach Start Lab: Frontend (S3) erreichbar, Backend „unbekannt“, weil die Instanz noch bootete. Einige Minuten später ohne jeden Eingriff: gleiche IP 32.199.64.31, gleiche URLs, `/version` meldet weiterhin 1.4.0. Die App läuft also wieder von selbst, nur mit Verzögerung. |
| Einrichtung ändern (z. B. neue `Environment=` in der Unit) | `tofu plan` zeigt `aws_instance` **must be replaced** (wegen `user_data_replace_on_change`). Elastic IP bleibt, neue Instanz hat keine `/etc/tictactest.env`: Version muss neu deployt werden | `Environment=TEST=1` in der Unit: `tofu plan` zeigt `aws_instance.tictactest must be replaced` (`user_data` forces replacement) und `aws_eip_association` must be replaced, *2 to add, 0 to change, 2 to destroy*. Die Elastic IP selbst bleibt. Die neue Instanz startet ohne `/etc/tictactest.env`, also muss die Version danach neu deployt werden (Deploy von Hand). Änderung danach zurückgenommen. |
| `tofu destroy` + `tofu apply` | Neue Elastic IP, neuer Bucket-Name, neue Instanz-ID. Danach Backend und Frontend neu deployen (Auftrag 3: dieselben Werte in GitHub anpassen) | Durchgespielt beim Wechsel auf ein neues Learner-Lab-Konto (leeres Konto, entspricht `destroy` + `apply`) und beim Umstellen auf zufällige Bucket-Namen: neue Instanz-ID, neue IP, neuer Bucket-Name, neue Frontend-URL. Danach `sh scripts/github-aws-config.sh` und Backend und Frontend neu deployen. |

## Automatisches Deployment (Auftrag 3)

> Seit Auftrag 324-3 vergleicht `deploy.yml` mit der Version, die in der Umgebung läuft, nicht mehr mit dem
> vorherigen Tag; der Job `changes` ist weg. Siehe [Promotion nach prod und Hotfix](#promotion-nach-prod-und-hotfix-auftrag-324-3).

Ein Tag `v*` startet den Release-Workflow (`docker-publish.yml`). Nach dem Release bestimmte der Job `changes`
mit `scripts/changed-parts.sh`, welche Teile sich seit dem vorherigen Release geändert haben, und ruft
`deploy.yml` nur für diese Teile auf. Deployt werden die Artefakte aus dem GitHub-Release, nichts wird neu gebaut.
`tofu apply` bleibt manuell. Ein Push auf `main` ohne Tag startet nur CI, kein Deployment.

### Secrets-Konzept

| Zugangsdaten | Herkunft | Gültigkeit | Ablage |
| --- | --- | --- | --- |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | Learner Lab, AWS Details | eine Session (ca. 4 h) | GitHub **Secrets** |
| `github.token` | von GitHub pro Lauf erzeugt | ein Workflow-Lauf | automatisch, nichts abzulegen |
| `BUMP_PR_TOKEN` | Personal Access Token (Dev-Container-Bump) | bis zum Ablaufdatum des Tokens | GitHub **Secrets** |
| `AWS_REGION` | Learner Lab (ein Konto für beide Umgebungen) | fest | Repository-**Variable** |
| `INSTANCE_ID`, `FRONTEND_BUCKET`, `VERSION_URL`, `FRONTEND_URL` | `tofu output` der jeweiligen Umgebung | bis zum nächsten `tofu apply` dieser Umgebung | **Environment Variables** in `staging` und `prod`, gleiche Namen |
| `terraform.tfstate`, privater SSH-Schlüssel, `ssh_cidr` | lokal | – | **nicht in GitHub** (State und Schlüssel nur lokal, `ssh_cidr` braucht nur `tofu`) |

**Secrets oder Variables:** Secrets sind verschlüsselt, lassen sich nach dem Setzen nicht mehr lesen und
erscheinen in Logs als `***`. Variables sind Klartext und für alle mit Lesezugriff sichtbar. Region, Instanz-ID,
Bucket und URLs sind ohnehin öffentlich (die URLs stehen im Frontend), darum sind sie Variables.

**Neue Credentials nach jedem Lab-Start:** Credentials nach `~/.aws/credentials` kopieren, dann im Repo-Root
`sh scripts/github-aws-config.sh`. Das Skript setzt die drei Secrets (Wert über stdin, nie in der Ausgabe).
Nach einem `tofu apply` zusätzlich die Umgebung angeben: `sh scripts/github-aws-config.sh staging prod` legt die
Environments an und setzt ihre Variables aus `tofu output` von `infra/envs/<env>`.

![Skript setzt Secrets und die Variables von staging und prod: gleiche Namen, andere Werte](img/github-environments.png)

**Environment Secrets: keine.** Deployt wird über SSM, es gibt keinen SSH-Schlüssel in GitHub. Das einzige Geheimnis
sind die AWS-Zugangsdaten, und die gelten für beide Umgebungen (ein Learner-Lab-Konto), darum Repository-Secrets.
Mit einem AWS-Konto pro Umgebung wären sie Environment Secrets. Die alten Repository-Variables `INSTANCE_ID`,
`FRONTEND_BUCKET`, `VERSION_URL`, `FRONTEND_URL` sind gelöscht: Fehlt ein Wert im Environment, soll der Job
scheitern statt still den Wert von staging zu nehmen.

**Nach `tofu destroy` + `tofu apply` einer Umgebung** ändern sich ihre `INSTANCE_ID`, `FRONTEND_BUCKET`,
`FRONTEND_URL` und `VERSION_URL` (neue Elastic IP). Nichts davon wird von Hand abgetippt:
`sh scripts/github-aws-config.sh <env>` setzt alle vier aus `tofu output`, ins richtige Environment. Vergisst man das
Skript, scheitert der nächste Deploy an der Versionsprüfung. Kontrolle: **Actions → Show environment**.

**Release mit abgelaufenen Credentials:** Der erste Schritt jedes Deploy-Jobs (`aws sts get-caller-identity`)
schlägt fehl, der Workflow wird rot mit der Meldung „AWS credentials missing or expired“. Der Release selbst
existiert trotzdem. Nachdeployen: Lab starten, Skript ausführen, dann **Actions → Deploy → Run workflow** mit
der Version.

**Wer sieht die Secrets?** Lesen kann sie niemand, auch nicht Admins. Benutzen kann sie jeder mit Schreibrecht,
indem er einen Workflow schreibt, der sie verwendet. Die Maskierung in Logs greift nur beim exakten Wert: Ein
Base64-kodiertes oder zerstückeltes Secret wäre im Log lesbar. Workflows aus Pull Requests von Forks erhalten
keine Secrets. Unser Deploy läuft nur bei einem Tag oder von Hand, ein PR kann ihn nie auslösen.

**Schaden bei einem Leak:** Voller Zugriff auf das Lab-Konto (Instanzen, Buckets, Kosten), bis die Session
abläuft oder das Lab zurückgesetzt wird. Reaktion: Lab beenden bzw. zurücksetzen, prüfen, welche Ressourcen
existieren, neue Werte setzen, Logs auf weitere Leaks prüfen.

**In einem Unternehmen: OIDC.** Statt gespeicherter Schlüssel stellt GitHub pro Lauf ein kurzlebiges
OIDC-Token aus. Eine IAM-Rolle in AWS vertraut diesem Token, eingeschränkt auf Repository, Branch oder
Environment (`aws-actions/configure-aws-credentials` mit `role-to-assume`). Es gibt dann gar keine langlebigen
Secrets mehr. Im Learner Lab geht das nicht, weil keine eigenen IAM-Rollen erlaubt sind.

### Änderungen zwischen Releases erkennen

| Pfad | Teil |
| --- | --- |
| `src/main/`, `settings.gradle`, `gradle/`, `gradlew*` | Backend |
| `build.gradle` ohne die Zeile `version = ...` | Backend |
| `frontend/` | Frontend |
| Tests, Doku, `infra/`, `.github/`, `.devcontainer/`, Versionszeile in `build.gradle` | keiner |

Die Versionszeile zählt nicht, weil sie sich in jedem Release ändert und sonst jeder Release ein
Backend-Release wäre.

- **Vergleich mit dem vorherigen Release-Tag**, nicht mit dem letzten Commit: Ein Release enthält alle Commits
  seit dem letzten Release. Ändert der vorletzte Commit das Backend und der letzte nur die Doku, muss das
  Backend trotzdem deployt werden.
- **Erster Release** (kein vorheriger Tag): Noch nichts ist deployt, also werden beide Teile deployt.
- **Warum der `paths`-Filter nicht hilft:** GitHub wertet `paths` bei Tag-Pushes nicht aus, und er würde mit dem
  Push vergleichen, nicht mit dem vorherigen Release.

### Backend deployen

Per SSM schreibt der Workflow die Version nach `/etc/tictactest.env` und startet den Dienst neu. Die Instanz
lädt das JAR dieses Releases selbst (mit Prüfsumme). Danach muss das JAR auf der Instanz ein ganzes Spiel
spielen, und `/version` muss innerhalb von 2 Minuten genau die neue Version melden, sonst wird der Workflow rot.
`concurrency` verhindert parallele Deployments: Ein zweites wartet, statt das laufende abzubrechen.

- **Spielende während des Neustarts** verlieren ihre laufende Partie, ttyd zeigt „Reconnecting…“. Verhindern
  liesse sich das, indem man wartet, bis niemand verbunden ist, oder mit zwei Instanzen hinter einem
  Load Balancer (Blue/Green).
- **Nach einem Neustart im Learner Lab** liest systemd die Version aus `/etc/tictactest.env` auf der Disk der
  Instanz.

### Frontend deployen

Der Inhalt von `tictactest-frontend-<version>.zip` aus dem Release wird mit `aws s3 sync --delete` hochgeladen.
Ohne `config.js` wüsste das Frontend die Adresse der Konsole nicht, das iframe bliebe leer und die
Backend-Version „unbekannt“. Zwei Dinge schützen die Datei: `--exclude config.js` (ausgeschlossene Dateien
werden weder hochgeladen noch gelöscht) und der Prüfschritt, der nach jedem Deployment `version.txt` und
`config.js` abruft.

### Gezielt eine Version deployen

**Actions → Deploy → Run workflow** mit der Version (ohne `v`) deployt Backend und Frontend dieser Version.

| Test | Ergebnis |
| --- | --- |
| Rollback auf `1.3.0` | Erster [Lauf](https://github.com/okurshike/450-tictactest-mvk/actions/runs/45488916730): Backend 1.3.0, Frontend-Prüfung rot („serves 1.7.0 instead of 1.3.0“), weil `aws s3 sync` gleich grosse, lokal ältere Dateien überspringt. Behoben mit `touch` vor dem Sync, danach [Lauf](https://github.com/okurshike/450-tictactest-mvk/actions/runs/45489430044) grün: Backend und Frontend 1.3.0. |
| Kaputter Release (`9.9.9`) | [Lauf](https://github.com/okurshike/450-tictactest-mvk/actions/runs/45489568872) rot: „Deployment of 9.9.9 failed on the instance“, Frontend-Download 404, Frontend unverändert. Mit Deploy `1.7.0` ([Lauf](https://github.com/okurshike/450-tictactest-mvk/actions/runs/45489644194)) lief nach 21 s wieder eine funktionierende Version. |
| `tofu destroy` + `tofu apply` | Beim Wechsel des Learner-Lab-Kontos durchgespielt: neue Instanz-ID, neue IP, neuer Bucket. Ablauf: `tofu apply`, `sh scripts/github-aws-config.sh` (passt `INSTANCE_ID`, `FRONTEND_BUCKET`, `VERSION_URL`, `FRONTEND_URL` an), dann Deploy von Hand mit der aktuellen Version. |
| Abgelaufene Credentials | [Lauf](https://github.com/okurshike/450-tictactest-mvk/actions/runs/45484135143): rot im ersten Schritt `Check AWS credentials` mit `ExpiredToken` und der Meldung „AWS credentials missing or expired …“. Nichts wurde deployt. Danach Credentials erneuert, Skript ausgeführt, Deploy von Hand. |

- **Rollback auf `v1.2.0`** geht nicht vollständig: Das Frontend-Archiv gibt es erst seit `v1.3.0`, der Download
  liefert 404. Darum Rollback auf `1.3.0`.
- **Kaputter Release:** Der Release-Workflow spielt vor dem Veröffentlichen ein Testspiel mit dem JAR. Ein JAR,
  das nicht startet, wird also gar nicht veröffentlicht. Die Prüfung im Deploy testen wir mit einer Version,
  die es nicht gibt (`9.9.9`).
- **Nach `tofu destroy` + `tofu apply`** ändern sich Instanz-ID, IP und Bucket-Name.
  `sh scripts/github-aws-config.sh` überträgt die neuen Werte nach GitHub, danach Deploy von Hand mit der
  aktuellen Version.

### Nachweis der Trennung

| Release | Änderung | `changes` | Ergebnis |
| --- | --- | --- | --- |
| `v1.5.0` | Farbe in `frontend/style.css` | backend=false, frontend=true | [Lauf](https://github.com/okurshike/450-tictactest-mvk/actions/runs/45486013945): nur `deploy / frontend`, Backend übersprungen. Live: Backend 1.4.0, Frontend 1.5.0 ![v1.5.0](img/v1.5.0.png) |
| `v1.6.0` | Begrüssung in `main()` | backend=true, frontend=false | [Lauf](https://github.com/okurshike/450-tictactest-mvk/actions/runs/45487053829): nur `deploy / backend`, Frontend übersprungen. Live: Backend 1.6.0, Frontend 1.5.0 ![v1.6.0](img/v1.6.0.png) |
| `v1.7.0` | Farbe und Begrüssung | backend=true, frontend=true | [Lauf](https://github.com/okurshike/450-tictactest-mvk/actions/runs/45488058769): beide Deploy-Jobs grün. Live: Backend 1.7.0, Frontend 1.7.0 ![v1.7.0](img/v1.7.0.png) |
| Push auf `main` ohne Tag | Dev-Container-Bump (577c715) | kein Release, kein Deploy | Nur [CI](https://github.com/okurshike/450-tictactest-mvk/actions/runs/45488709806) und [Coverage History](https://github.com/okurshike/450-tictactest-mvk/actions/runs/45488709624) liefen, kein Release- oder Deploy-Lauf |

### Reflexion und Promotion

#### Weg einer Änderung

```mermaid
flowchart LR
  A[Commit in src/main] --> B[PR, CI grün] --> C[Merge auf main] --> D[Tag v*]
  D --> E[Release: JAR bauen, Testspiel, GitHub-Release]
  E --> F[changes: backend=true]
  F --> G[SSM: Version setzen, Dienst neu starten]
  G --> H[Prüfung /version]
```

```mermaid
flowchart LR
  A[Commit in frontend/] --> B[PR, CI grün] --> C[Merge auf main] --> D[Tag v*]
  D --> E[Release: Frontend-ZIP mit version.txt]
  E --> F[changes: frontend=true]
  F --> G[ZIP laden, aws s3 sync ohne config.js]
  G --> H[Prüfung version.txt und config.js]
```

**Automatisiert:** Build, Release, Änderungserkennung, Deployment, Prüfung der laufenden Version.
**Manuell:** `tofu apply`, Credentials nach jedem Lab-Start erneuern (`scripts/github-aws-config.sh`).

#### Mehrere Umgebungen

- Ein State pro Umgebung, über Workspaces oder je eine `.tfvars`-Datei (dev, staging, prod).
- Der Umgebungsname muss in jeden Ressourcennamen: `key_name = "tictactest"` und der Name der Security Group
  würden sonst kollidieren.
- Gleich bleibt der Aufbau (Instanz, EIP, Bucket, Dienst). Unterschiedlich sind Name, Instanzgrösse, erlaubte
  SSH-Adressen und die Zugangsdaten.

#### Promotion-Strategie

- **Dasselbe Artefakt** geht nach dev, staging und prod. Einmal bauen, damit in prod genau das läuft, was
  getestet wurde. Ein neuer Build pro Umgebung könnte andere Abhängigkeiten enthalten.
- **Auslöser:** Tag → dev automatisch. Staging, wenn Smoke- und E2E-Tests auf dev grün sind. Prod per Knopf
  über **GitHub Environments mit Required Reviewers**: Nur freigegebene Personen dürfen nach prod deployen.
- **Prüfung vor der nächsten Umgebung:** E2E-Tests gegen die laufende Umgebung (ganzes Spiel über die
  Konsole), dazu die Versionsabfrage.
- **Änderungserkennung bei mehreren Umgebungen:** Der Vergleich mit dem vorherigen Tag reicht nicht mehr, weil
  staging zwei Releases hinter dev sein kann. Man müsste mit der Version vergleichen, die in der jeweiligen
  Umgebung tatsächlich läuft (`/version` bzw. `version.txt`).

## Promotion nach prod und Hotfix (Auftrag 324-3)

### Ablauf

```mermaid
flowchart LR
  T[Tag vX.Y.Z] --> R[Release-Workflow: Build, Tests, Pre-release]
  R --> G1[deploy.yml staging: gate]
  G1 --> D1[deploy: nur Geändertes, Smoke-Test, Umgebungsprüfungen]
  D1 --> A[Abnahme, Protokoll, Release annehmen]
  A --> P[Deploy von Hand: prod]
  P --> G2[gate: G3.1, G4.1–G4.3]
  G2 --> F{Freigabe Required Reviewer}
  F --> D2[deploy prod: nur Geändertes, Smoke-Test, Umgebungsprüfungen]
```

- **Ein Push auf `main` deployt nichts.** Nur ein Tag startet den Release, und der deployt nur nach staging.
- **prod** nur über **Actions → Deploy → Run workflow**, *Use workflow from* `main`, Umgebung `prod`, Version
  ohne `v`. Derselbe Weg dient für Promotion, Rollback und Re-Deploy.
- **Dieselben Artefakte:** `deploy.yml` baut nichts, es lädt JAR und Frontend-ZIP aus dem GitHub-Release. Der
  Job schreibt die SHA-256 des laufenden JAR und des Frontend-ZIP in die Zusammenfassung des Laufs, so lässt
  sich staging mit prod vergleichen.

| Job in `deploy.yml` | Was | Gate |
| --- | --- | --- |
| `gate` | Release hat alle drei Assets; für prod zusätzlich `scripts/prod-gate.sh` | G3.1, G4.1–G4.3 |
| `deploy` (Environment staging/prod) | Credentials prüfen, mit laufender Version vergleichen, nur Geändertes deployen, Smoke-Test, Umgebungsprüfungen, Report als Artefakt | G3.2–G3.4, G4.6, Austritt prod |

`gate` läuft **vor** der Freigabe. Fällt ein Gate durch, wird die Freigabe gar nicht erst angefragt.

### Schutz von prod

| Einstellung (Environment `prod`) | Wert | Warum |
| --- | --- | --- |
| Required Reviewers | `okurshike` | G4.6. Einzelperson: ich gebe selbst frei, deshalb ist *Prevent self-review* aus (bewusste Abweichung, Testkonzept 10.8) |
| Deployment branches and tags | nur Branch `main` | siehe unten |
| Variablen | `INSTANCE_ID`, `FRONTEND_BUCKET`, `FRONTEND_URL`, `VERSION_URL`, `CONSOLE_URL` | gleiche Namen wie staging, Werte aus `tofu output` (`scripts/github-aws-config.sh`) |

**Warum nur `main` und keine Tags?** Läuft ein Deploy aus einem Tag, wird die `deploy.yml` **dieses Tags**
verwendet. Ein alter Tag (z. B. `v1.8.0`) hat eine `deploy.yml` ohne Gates: Darüber käme sogar ein abgelehnter
Release nach prod. Ein Hotfix-Branch könnte die Gates sogar selbst entfernen. Mit „nur `main`“ laufen immer die
aktuellen, per PR geprüften Gates. Die Version, die deployt wird, ist ein Eingabefeld und unabhängig davon, aus
welchem Ref der Workflow läuft. Darum braucht auch der Hotfix-Tag keine eigene Regel. staging bleibt offen, weil
der Release-Workflow aus dem Tag heraus nach staging deployt.

**Secrets:** Die AWS-Credentials sind Repository-Secrets, weil beide Umgebungen im selben Learner-Lab-Konto
liegen; mit einem eigenen Konto für prod kämen sie als Environment-Secrets nach `prod`. Die Variablen sind pro
Environment. Der Job `gate` hat kein Environment (sonst würde er selbst auf die Freigabe warten), deshalb liest er
die URLs aus den Repository-Variablen `STAGING_*` und `PROD_*`, die dasselbe Skript setzt. Im Workflow ist keine
Adresse fest eingetragen.

### Änderungserkennung pro Umgebung

`deploy.yml` liest vor dem Deployment `/version` (Backend) und `version.txt` (Frontend) der Zielumgebung und ruft
`scripts/changed-parts.sh <laufend> <Ziel>` getrennt für beide Teile auf. Deployt wird nur, was sich zwischen der
**dort laufenden** Version und dem Ziel geändert hat. Beispiel: prod 1.7.0, Ziel 1.8.1 → alle Änderungen aus 1.8.0
und 1.8.1, auch wenn 1.8.0 nie auf prod war. Bei einem Rollback funktioniert der Vergleich in die andere Richtung.
Ist die Umgebung nicht erreichbar oder die Version unbekannt, wird beides deployt. Der Smoke-Test erwartet für
jeden Teil entweder die neue Version (deployt) oder die bisherige (unverändert).

### Abgelaufene Credentials vor der Freigabe

Die Freigabe kann Tage nach dem staging-Deployment kommen, Learner-Lab-Credentials gelten nur wenige Stunden.

- Der Job `deploy` prüft als Erstes `aws sts get-caller-identity` und bricht **vor** jeder Änderung ab. Ein
  abgelaufenes Token richtet also keinen Schaden an, es gibt nie ein halbes Deployment.
- **Vorgehen:** Learner Lab starten, `sh scripts/github-aws-config.sh`, dann im Lauf **Re-run failed jobs**. Der
  Job fragt die Freigabe erneut an und läuft mit den neuen Secrets. Gates und Freigabe-Entscheid bleiben gültig,
  solange sie nicht älter als 7 Tage sind (Testkonzept 10.6).
- **Besser:** Freigabe erst erteilen, wenn das Lab läuft und die Secrets frisch sind. Die Freigabe ist ein
  Klick, der eigentliche Entscheid steht im Abnahmeprotokoll.
- In einem echten AWS-Konto würde man statt gespeicherter Keys OIDC verwenden (kurzlebige Rolle pro Lauf); das
  Learner Lab erlaubt keine eigenen IAM-Rollen.

### Hotfix: Vermutungen aus 324-1 geprüft

| Frage | Vorher (geprüft) | Jetzt |
| --- | --- | --- |
| Release, wenn der Tag nicht auf `main` liegt? | Nein, „Tagged commit is not on main“ | erlaubt, wenn der Tag auf `hotfix/X.Y.Z` liegt (Version = Branch-Name); jeder andere Branch wird weiterhin abgelehnt |
| Womit vergleicht die Änderungserkennung bei einem Hotfix-Tag? | `git describe` auf `vX.Y.Z^` = der prod-Tag, ab dem der Branch erstellt wurde. Für prod richtig, für staging falsch: staging läuft mit dem neueren Release, ein nur teilweise deployter Hotfix gäbe eine Mischung | Vergleich mit der laufenden Version jeder Umgebung, deshalb für beide richtig |
| Welcher Release ist „Latest“? | der zuletzt erstellte, also der Hotfix, obwohl es einen neueren gibt | Releases entstehen als Pre-release (nie „Latest“). Beim Annehmen eines Hotfix `--latest=false` angeben. Für das Deployment egal: Die Instanz liest die Version aus `/etc/tictactest.env`, nie „Latest“ (auch nicht nach einem Neustart) |
| Changelog? | Der Hotfix-Branch hat nur `[X.Y.Z]`; auf `main` fehlt der Eintrag | Beim Merge nach `main` den Abschnitt `[X.Y.Z]` an der richtigen Stelle einfügen; der nächste Release nennt den Fix unter *Fixed* |
| Dev-Container-Bump? | Der Release öffnete einen Bump-PR, der `main` auf das Image der älteren Version gesetzt hätte | kein Bump-PR für Hotfix-Tags |

### Hotfix-Anleitung (Notfall)

Beispiel: prod läuft `1.9.0` mit einem dringenden Fehler, staging hat `1.10.0` in der Abnahme, `main` hat weitere
Commits. Der Hotfix wird `1.9.1`.

1. **Rollback oder Hotfix?** Gibt es eine frühere angenommene Version ohne den Fehler, zuerst Rollback
   (unten). Hotfix nur, wenn der Fehler auch dort steckt.
2. **Branch ab dem prod-Tag:**
   ```sh
   git fetch --tags
   git switch -c hotfix/1.9.1 v1.9.0
   ```
3. **Regressionstest zuerst:** Test schreiben, der den Fehler zeigt, `./gradlew test` muss **rot** sein. Committen.
4. **Fix:** nur der Fix, `./gradlew build` grün. Committen.
5. **Version:** `version = '1.9.1'` in `build.gradle`, `## [1.9.1] - JJJJ-MM-TT` mit *Fixed* in `CHANGELOG.md`.
   Committen, `git push -u origin hotfix/1.9.1` (CI läuft auf dem Branch).
6. **Tag auf dem Hotfix-Branch:**
   ```sh
   git tag -a v1.9.1 -m "Hotfix v1.9.1"
   git push origin v1.9.1
   ```
   Der Release-Workflow baut, testet, erstellt den Pre-release und deployt nach staging (die Abnahme von 1.10.0
   pausiert).
7. **Kurze Abnahme auf staging:** TC-14 Schritte 1–4 und der behobene Fehler. Protokoll
   `docs/abnahme/v1.9.1.md`.
8. **PR `hotfix/1.9.1` → `main`** mit Protokoll und CHANGELOG-Abschnitt, mergen. Das Gate verlangt das Protokoll
   auf `main`. Der Merge bringt nichts nach prod: prod bekommt nur die Release-Dateien von `v1.9.1`.
9. **Annehmen:** `gh release edit v1.9.1 --prerelease=false --latest=false`
10. **Nach prod:** Actions → Deploy → Run workflow, *Use workflow from* `main`, Version `1.9.1`, Umgebung `prod`.
    `gate` prüft, dann Freigabe erteilen. Smoke-Test und Umgebungsprüfungen müssen grün sein.
11. **staging zurück:** Deploy von Hand mit Version `1.10.0` nach staging. 1.10.0 enthält den Fix nicht und darf
    nicht nach prod: Der nächste Release (`1.10.1` aus `main`, mit dem Fix) ersetzt ihn, 1.10.0 als abgelehnt markieren.

**Rollback:** Actions → Deploy, Version = eine frühere **angenommene** Version, Umgebung `prod`. Das Gate
erkennt den Rollback (Ziel älter als prod), überspringt die staging-Prüfung, lässt aber keinen Pre-release und
keinen abgelehnten Release zu. Danach den Release, von dem zurückgesetzt wurde, als abgelehnt markieren.

### Nachweis

| Fall | Lauf | staging vorher → nachher | prod vorher → nachher |
| --- | --- | --- | --- |
| 1 Normale Promotion | Release [v1.8.1](https://github.com/okurshike/450-tictactest-mvk/actions/runs/49399302752) automatisch nach staging, [Abnahme](abnahme/v1.8.1.md) freigegeben, Release angenommen, [Promotion](https://github.com/okurshike/450-tictactest-mvk/actions/runs/49406973412) nach prod nach Freigabe. **Gleiche Dateien:** JAR `a89fe772d7d1ccf50a193dff4a9687b544dd54941731987159c4b4935b8bdc3f` und Frontend-ZIP `6927ec16a3bd72f16dc2d9066de9a2e1c4b7b15f0c7014cfca98815d9ed290c0` auf staging und prod identisch (Zusammenfassung der beiden Läufe) | 1.8.0 → 1.8.1 | 1.7.0 → 1.8.1 |
| 2 Abgelehnter Release und Überspringen | v1.8.0 bei der [Abnahme](abnahme/v1.8.0.md) abgelehnt (Regeln 1–9), Titel „ABGELEHNT“, Pre-release; [Deploy nach prod](https://github.com/okurshike/450-tictactest-mvk/actions/runs/49408147271) vom Gate abgelehnt („v1.8.0 was rejected in the Abnahme and never goes to prod“, `deploy` übersprungen). prod blieb auf 1.7.0. Der nächste Release 1.8.1 wurde freigegeben, prod erhielt in der [Promotion](https://github.com/okurshike/450-tictactest-mvk/actions/runs/49406973412) alle Änderungen seit 1.7.0 (STAGING-Hinweis aus 1.8.0, Regel-Korrektur aus 1.8.1, Backend wegen `build.gradle`) | 1.8.0 (abgelehnt) → 1.8.1 | 1.7.0 → 1.7.0 → 1.8.1 |
| 3 Fehlgeschlagenes Gate | `CONSOLE_URL` von staging absichtlich auf `http://44.216.54.193/kaputt` gesetzt, Deploy staging 1.8.1: [Lauf](https://github.com/okurshike/450-tictactest-mvk/actions/runs/49403729194) rot, „Smoke test: web console … answers 404“. Promotion 1.8.1 nach prod: [Lauf](https://github.com/okurshike/450-tictactest-mvk/actions/runs/49403982996), `gate` rot „last deployment to staging is 'failure'“, `deploy` übersprungen, keine Freigabe angefragt. Danach URL korrigiert, staging neu deployt | 1.8.1 → 1.8.1 (rot, dann wieder grün) | 1.7.0 → 1.7.0 |
| 4 Hotfix | **nicht durchgespielt** (Zeit). Umgesetzt sind Release-Workflow (Tag auf `hotfix/X.Y.Z`), Änderungserkennung gegen die laufende Version und die [Anleitung](#hotfix-anleitung-notfall); geplanter Fall: Unentschieden zeigt das Endbrett nicht an (Regressionstest zuerst), Hotfix 1.8.2 ab `v1.8.1` | – | – |
| 5 Rollback | [Deploy von Hand](https://github.com/okurshike/450-tictactest-mvk/actions/runs/49408575164) Version 1.7.0 nach prod: `gate` erkennt den Rollback (Ziel älter als prod), überspringt die staging-Prüfung, prüft aber, dass 1.7.0 angenommen ist; nach Freigabe beide Teile zurück (JAR `5778472e…1e23`, Frontend-ZIP `66f82514…85fc`), Smoke-Test „frontend 1.7.0, backend 1.7.0, console 200“, Umgebungsprüfungen grün. Rollback als Übung: 1.8.1 hat keinen Fehler und wird deshalb nicht als abgelehnt markiert | 1.8.1 → 1.8.1 | 1.8.1 → 1.7.0 |
