# Umgebungskonzept TicTacTest

Auftrag 324-1. Dieses Dokument beschreibt, **welche** Umgebungen es gibt und **wie** ein Release durch sie läuft.
**Wann** ein Release weiter darf und **wer** das entscheidet (Quality Gates, Freigabe, Rollback-Bedingungen), steht im
[Testkonzept](testkonzept.md), Kapitel 8–11. Die Entscheidungspunkte **E1–E4** unten sind dort die Gates G1–G4.

| Heute | Künftig |
| --- | --- |
| Devcontainer bzw. lokale Web-Konsole (Web-App-Auftrag 1) | **dev** |
| EC2-Instanz + S3-Frontend in AWS, mit OpenTofu (Web-App-Auftrag 2) | **staging** |
| Tag `v*` → GitHub-Release → automatisches Deployment (Web-App-Auftrag 3) | Weg **dev → staging** |
| – | **prod** (Auftrag 324-2) |

## 1. Wozu mehrere Umgebungen?

### 1.1 Was gehört bei uns zur AWS-Umgebung?

| Bestandteil | In unserer AWS-Umgebung |
| --- | --- |
| Infrastruktur | EC2-Instanz (`t2.micro`, Amazon Linux 2023), Elastic IP, Security Group, Key Pair, S3-Bucket mit Static Website, `LabInstanceProfile`, OpenTofu-State |
| Konfiguration | `config.js` im Bucket (URL der Konsole), `/etc/tictactest.env` (`VERSION=`), systemd-Unit, nginx-Konfiguration, Tofu-Variablen (`ssh_cidr`, Region), GitHub Variables (`INSTANCE_ID`, `FRONTEND_BUCKET`, URLs) |
| Artefakt | `tictactoe-X.Y.Z.jar` + Prüfsumme und `tictactest-frontend-X.Y.Z.zip` aus dem GitHub-Release |
| Daten | heute keine fachlichen Daten. Technisch: Logs im Journal der Instanz, Coverage-Verlauf im Branch `coverage-data` |
| Personen | ich (Learner-Lab-Konto, SSH-Schlüssel, GitHub-Admin), die Pipeline (GitHub Secrets), Spielerinnen und Spieler (nur Browser) |

### 1.2 Welche Probleme hätte eine zweite Umgebung verhindert?

**Verhindert hätte sie** (weil der Fehler zuerst auf staging aufgefallen wäre und nicht bei den Spielenden):

- **Leere Konsole durch den WebGL-Renderer:** In manchen Browsern blieb der Text unsichtbar. Gefunden bei der Abnahme
  von Release B, auf staging wäre das vor prod aufgefallen.
- **Rollback mit `aws s3 sync`:** Beim Rollback auf 1.3.0 blieb `version.txt` auf 1.7.0, weil `sync` gleich grosse,
  ältere Dateien überspringt (Lauf 45488916730). Auf prod hätte das Frontend die falsche Version ausgeliefert.
- **Kaputter Release `9.9.9`:** Das Backend war offline, bis 1.7.0 wieder deployt war. Auf staging trifft das niemanden.

**Nicht verhindert hätte sie:**

- **Abgelaufene Learner-Lab-Credentials und Kontowechsel:** Das betrifft beide Umgebungen gleich.
- **Die SCP-Sperre für `GetBucketObjectLockConfiguration`:** Sie hätte `tofu apply` für staging und prod gleich blockiert.
- **Fehler, die schon in der CI auffallen**, z. B. ein Test, der nicht kompiliert: Dafür braucht es keine zweite Umgebung.

### 1.3 Warum genügt es nicht, lokal oder im Devcontainer zu prüfen?

Lokal läuft ein lokaler Build mit anderer Java-Version (21 statt Corretto 25), ohne nginx, ohne S3, ohne CORS über zwei
Origins und ohne das Learner Lab. Viele Fehler entstehen erst durch das Zusammenspiel dieser Teile: `config.js` aus
OpenTofu, Paketnamen in `user_data`, Berechtigungen der Instanz, Speicher bei vielen JVMs, Browser-Verhalten über HTTP.
Ausserdem prüft man lokal nicht das **Release-Artefakt**, sondern den eigenen Arbeitsstand.

### 1.4 Warum nicht direkt auf prod testen?

- Jeder Fehler trifft sofort echte Spielende, und ein Test kann prod selbst stören: Ein Lasttest füllt den Speicher,
  ein kaputter Release legt die Konsole lahm.
- Tests auf prod würden Testdaten erzeugen, sobald es Spielstände gibt.
- Ohne Abnahme vor prod fehlt der Ort, an dem Menschen einen Release **validieren**, bevor er wirkt.

### 1.5 Wer arbeitet wo, wer bemerkt Fehler?

| Umgebung | Wer arbeitet dort | Wer bemerkt Fehler |
| --- | --- | --- |
| dev | Entwicklerinnen und Entwickler | sie selbst, beim Ausprobieren und bei lokalen Tests |
| CI | niemand direkt, die Pipeline | die Pipeline (roter Build), sichtbar im PR |
| staging | Pipeline (Smoke-Tests), Tester, Product Owner, Beta-Tester | Smoke-Tests, Abnahme, Beta-Tester |
| prod | Spielerinnen und Spieler, Betrieb | Smoke-Test nach Deployment, Betrieb (Monitoring), im schlechtesten Fall die Spielenden |

### 1.6 Was wird komplizierter?

1. **Doppelte Infrastruktur:** zwei Tofu-States, zwei Sätze GitHub-Variablen, zwei Learner-Lab-Laufzeiten und Kosten.
2. **Verschiedene Versionen gleichzeitig:** Die Änderungserkennung kann nicht mehr einfach mit dem vorherigen Tag
   vergleichen (Szenario B).
3. **Verwechslungsgefahr:** falscher Bucket, falsche Instanz-ID, Test auf prod statt staging.
4. **Mehr Abläufe:** Promotion, Freigabe, Hotfix-Branches und Rückführung nach `main`.
5. **Konfigurationsdrift:** staging und prod laufen auseinander, wenn eine Änderung nur auf einer Seite gemacht wird.

### 1.7 Genügt manchmal eine einzige Umgebung?

Ja: bei Prototypen, Lernprojekten ohne echte Nutzende, internen Werkzeugen mit wenigen Personen oder wenn ein Ausfall
nichts kostet. Für TicTacTest war eine Umgebung genug, solange nur ich gespielt habe.

### 1.8 Ergebnisse aus dem Plenum

> TODO: Nach dem Plenum ergänzen. Unsere drei wichtigsten Gründe für mehrere Umgebungen:
> 1. Fehler treffen zuerst nicht die Spielenden (Isolation).
> 2. Das Release-Artefakt wird unter prod-nahen Bedingungen geprüft, bevor es wirkt.
> 3. Es gibt einen Ort für die Abnahme (Validierung) durch Menschen.
>
> Was dadurch komplizierter wird: verschiedene Versionen gleichzeitig im Griff haben.

## 2. Umgebungsmatrix

**U** = in diesem Projekt umgesetzt bzw. für Auftrag 324-2 geplant, **K** = nur konzeptionell.

| Kriterium | dev | staging | prod |
| --- | --- | --- | --- |
| Zweck | entwickeln, ausprobieren (U) | Release-Artefakt prod-nah prüfen und abnehmen (U) | Spielbetrieb für echte Spielende (U) |
| Wer benutzt die Umgebung? | Entwicklerin/Entwickler (U) | Pipeline, Tester, Product Owner, Beta-Tester (K: Rollen ausser mir) | Spielerinnen und Spieler (U) |
| Wo läuft sie? | Devcontainer, lokal (U) | AWS (bestehende Umgebung) (U) | AWS (neu, Auftrag 324-2) (U) |
| Was wird deployt? | lokaler Build oder Release-Jar zum Nachstellen (U) | Release-Artefakte aus GitHub (U) | dieselben Release-Artefakte wie auf staging, nie neu gebaut (U) |
| Was löst ein Deployment aus? | Entwicklerin von Hand (U) | ein Release (Tag `v*`) (U) | manuelle Promotion nach Freigabe (Workflow mit Environment `prod`) (U) |
| Debug-Ausgaben, Log-Level | alles sichtbar, Stacktraces erlaubt (U) | wie prod, zusätzlich ttyd-Debug-Logs im Journal (K) | keine Stacktraces für Spielende, nur Journal (U: Spiel fängt Eingabeende ab) |
| Daten | Testdaten, dürfen verloren gehen, kein Backup (K) | nur künstliche Testdaten, keine echten Spielstände, darf jederzeit gelöscht werden (K) | echte Spielstände/Rangliste, dürfen nicht verloren gehen, tägliches Backup, Restore geübt (K) |
| Zugriff (App, Logs, SSH) | Entwicklerin, alles (U) | App: Team + Beta-Tester; Logs/SSM: Team; SSH nur Team-IP (U/K) | App: alle; Logs: Betrieb; SSH nur im Notfall, Deploy nur über die Pipeline (U/K) |
| Grösse der Infrastruktur | Laptop/Devcontainer (U) | wie prod (`t2.micro`), höchstens kleiner, mit dokumentiertem Unterschied (U) | `t2.micro`, später nach Lasttest grösser (U/K) |
| Darf jederzeit abgebaut werden? | ja (U) | ja, nach Abnahme; Wiederaufbau mit `tofu apply` + Deploy (U) | nein, nur geplant mit Ankündigung (K) |
| Woran erkennt man die Umgebung? | `localhost`-URL (U) | Umgebungsname im Seitentitel und als Banner „STAGING“, eigener Bucket-/Ressourcenname (K→324-2) | kein Banner, eigener Bucket-/Ressourcenname mit `prod` (K→324-2) |
| Konfiguration der Umgebung (eigene Zeile) | `frontend/config.js` im Repo (U) | `config.js` aus OpenTofu, GitHub-Environment `staging` (U) | `config.js` aus OpenTofu, GitHub-Environment `prod` mit eigenen Secrets (U) |
| Zugangsdaten der Pipeline (eigene Zeile) | keine (U) | Learner-Lab-Credentials im Environment `staging` (U) | eigene Credentials im Environment `prod`, nur nach Freigabe nutzbar (U/K) |
| Überwachung (eigene Zeile) | keine (U) | Smoke-Test nach jedem Deployment (U) | Smoke-Test nach jedem Deployment + regelmässiger Check von `/version` (K) |

### 2.1 Was muss auf staging und prod gleich sein?

- **Artefakt:** dasselbe Jar (gleiche Prüfsumme) und dasselbe Frontend-ZIP. Build once, deploy many.
- **Betriebssystem und Laufzeit:** Amazon Linux 2023, Corretto 25, ttyd 1.7.7 mit gleicher Prüfsumme, nginx-Konfiguration.
  Beides kommt aus derselben `user_data`-Vorlage.
- **Aufbau und Netzwerk:** Elastic IP, nginx vor ttyd auf `lo`, Port 80 offen, Port 22 nur für eine IP, S3 Static Website.
- **Start des Dienstes:** dieselbe systemd-Unit mit `-Xmx32m` und `--max-clients 10`.

### 2.2 Was darf oder muss sich unterscheiden?

| Unterschied | Woher kommt er? |
| --- | --- |
| URL der Konsole, Bucket-Name, Instanz-ID, IP | Infrastruktur (Tofu-Outputs) und Konfiguration (`config.js`, GitHub Variables) |
| Umgebungsname, Banner „STAGING“ | Konfiguration (`config.js` erhält `environment`) |
| Zugangsdaten der Pipeline | Konfiguration (GitHub Environments) |
| Instanzgrösse (falls staging kleiner sein muss) | Infrastruktur (Tofu-Variable pro Umgebung) |
| Version, die gerade läuft | Promotion-Stand (staging ist oft voraus) |

Nie unterschiedlich sein darf das **Artefakt**: Ein Unterschied im Jar oder im Frontend-ZIP würde die Abnahme auf
staging wertlos machen.

### 2.3 Wie verhindern wir, aus Versehen auf prod zu testen?

- Auf staging erscheint ein sichtbares Banner „STAGING“ und der Umgebungsname im Titel. prod hat beides nicht.
- Getrennte GitHub Environments mit getrennten Secrets: Der Deploy- und Test-Workflow für staging hat keine
  prod-Credentials.
- Ressourcennamen enthalten den Umgebungsnamen (`tictactest-staging-…`, `tictactest-prod-…`).
- Getrennter Tofu-State pro Umgebung (eigener Ordner bzw. Workspace), damit `tofu destroy` nur eine Umgebung trifft.
- Lasttests sind auf prod verboten (Testkonzept, Kapitel 12).

### 2.4 Vergleich mit einer anderen Gruppe

> TODO: Nach dem Plenum ergänzen: Wo haben wir anders entschieden, welche Zeilen haben wir übernommen?

## 3. Szenarien

### Szenario A – Normale Promotion

`v1.2.0` läuft auf staging und prod. `v1.3.0` wird erstellt, auf staging abgenommen und nach prod befördert.

| Schritt | `main` | dev | staging | prod |
| --- | --- | --- | --- | --- |
| Ausgangslage | v1.2.0 + 3 Commits | lokal | v1.2.0 | v1.2.0 |
| Tag `v1.3.0` auf `main`, Release-Workflow baut Artefakte | v1.3.0 | lokal | v1.2.0 | v1.2.0 |
| Automatisches Deployment nach staging, Smoke-Test grün (**E3**) | v1.3.0 | lokal | v1.3.0 | v1.2.0 |
| Abnahme auf staging bestanden, Freigabe erteilt (**E4**) | v1.3.0 | lokal | v1.3.0 | v1.2.0 |
| Promotion nach prod, Smoke-Test grün | v1.3.0 | lokal | v1.3.0 | v1.3.0 |

- **Artefakt:** die Assets des GitHub-Release `v1.3.0` (Jar + Prüfsumme, Frontend-ZIP). Für prod wird **nicht** neu
  gebaut: Ein neuer Build könnte andere Abhängigkeiten oder einen anderen Stand enthalten, dann wäre die Abnahme auf
  staging nichts mehr wert.
- **Auslöser:** Push → CI (keine Umgebung). Tag `v*` → Release und Deployment nach staging. Freigabe (manueller Knopf
  mit Required Reviewer) → Deployment nach prod.
- **Entscheidungspunkte:** E1 Merge nach `main`, E2 Tag setzen, E3 Release darf nach staging, E4 Release darf nach
  prod. Kriterien und Verantwortliche: [Testkonzept, Kapitel 9](testkonzept.md#9-quality-gates).

### Szenario B – Abgelehnter Release

`v1.3.0` ändert nur das Backend und fällt auf staging durch. `v1.4.0` ändert nur das Frontend, enthält aber `v1.3.0`
samt Korrektur und wird freigegeben.

| Schritt | `main` | staging | prod |
| --- | --- | --- | --- |
| Ausgangslage | v1.2.0 | v1.2.0 | v1.2.0 |
| `v1.3.0` (nur Backend) nach staging | v1.3.0 | v1.3.0 | v1.2.0 |
| Abnahme fällt durch, `v1.3.0` wird als abgelehnt markiert | v1.3.0 | v1.3.0 | v1.2.0 |
| Korrektur auf `main`, dann `v1.4.0` (Frontend-Änderung), Deployment nach staging: Backend **und** Frontend, weil staging mit 1.3.0 verglichen wird und die Korrektur im Backend liegt | v1.4.0 | v1.4.0 | v1.2.0 |
| Freigabe, Promotion nach prod: **beides**, weil prod 1.2.0 hat | v1.4.0 | v1.4.0 | v1.4.0 |

- **Nach prod muss beides:** Gegenüber 1.2.0 auf prod hat sich das Backend (aus 1.3.0 + Korrektur) und das Frontend
  geändert.
- **Vergleich mit dem vorherigen Tag funktioniert nicht mehr:** Er würde `v1.4.0` mit `v1.3.0` vergleichen und nur
  das Frontend nach prod bringen, prod hätte dann ein Backend von 1.2.0 mit einem Frontend von 1.4.0. Künftig wird mit
  der **Version verglichen, die in der Zielumgebung läuft**: Backend über `/version`, Frontend über `version.txt`.
  Ist die Version nicht lesbar (Umgebung neu), wird alles deployt.

### Szenario C – Hotfix

Auf prod läuft `v1.2.0`, Spielende melden einen dringenden Fehler (die Web-Konsole stürzt bei einer bestimmten
Eingabe ab). `v1.3.0` ist auf staging in der Abnahme, `main` hat unfertige Commits für `v1.4.0`.

1. **Ausgangsstand:** der Tag `v1.2.0`, also genau das, was auf prod läuft. Branch `hotfix/1.2.1` von `v1.2.0`.
   Ein Fix direkt auf `main` mit neuem Release würde die unfertigen 1.4.0-Commits und das nicht abgenommene 1.3.0
   mit nach prod bringen.
2. **Version:** `v1.2.1` (Patch, Semantic Versioning). Der Tag wird auf dem letzten Commit von `hotfix/1.2.1` gesetzt,
   nicht auf `main`.
3. **Testort:** Möglichkeiten:
   - **staging kurz umbelegen** (gewählt): `v1.2.1` nach staging, abnehmen, nach prod, danach `v1.3.0` erneut nach
     staging deployen. Vorteil: keine zusätzliche Infrastruktur, prod-nah. Nachteil: Die Abnahme von 1.3.0 wird
     unterbrochen und muss nach dem Zurücksetzen fortgesetzt werden.
   - **Eigene Hotfix-Umgebung** mit `tofu apply` (zweiter State): Vorteil: staging bleibt bei 1.3.0. Nachteil: dauert
     länger, kostet, ist im Learner Lab mühsam.
   - **Nur CI-Tests, direkt nach prod:** schnell, aber ohne Prüfung in einer Umgebung. Nur im Notfall mit Rollback-Plan.
4. **Zurück nach `main`:** PR von `hotfix/1.2.1` nach `main` (oder Cherry-Pick des Fix-Commits), mit CHANGELOG-Eintrag.
   Vergisst man das, kommt der Fehler mit der nächsten Promotion (1.3.0 oder 1.4.0) zurück nach prod (Regression).
5. **In 1.3.0:** 1.3.0 enthält den Fix nicht und darf **ohne Fix nicht** nach prod. Entweder wird `v1.3.1` aus
   `main` (mit Fix) erstellt, oder man lehnt 1.3.0 ab und wartet auf 1.4.0 mit Fix.
6. **Vermutungen zum heutigen Release-Prozess** (prüfen in Auftrag 324-3):
   - Der Release-Workflow prüft, dass der Tag auf `main` liegt → ein Tag auf `hotfix/…` wird abgelehnt.
   - Die Änderungserkennung nimmt den vorherigen Tag aus `git describe` → bei `v1.2.1` neben `v1.3.0` falsch.
   - GitHub markiert den zuletzt erstellten Release als „Latest“ → `v1.2.1` würde 1.3.0 als „Latest“ ablösen.
   - Der Bump-PR für das Devcontainer-Image geht immer nach `main` und kann bei einem Hotfix stören.
   - Die CHANGELOG-Prüfung erwartet einen Abschnitt `[1.2.1]`, der dann auch auf `main` fehlen kann.

```mermaid
gitGraph
  commit id: "1.2.0" tag: "v1.2.0"
  commit id: "feature A"
  commit id: "1.3.0" tag: "v1.3.0"
  branch hotfix/1.2.1
  checkout hotfix/1.2.1
  commit id: "Fix Absturz"
  commit id: "1.2.1" tag: "v1.2.1"
  checkout main
  commit id: "feature B (1.4.0, unfertig)"
  merge hotfix/1.2.1 id: "Fix nach main"
  commit id: "1.3.1" tag: "v1.3.1"
```

> Hinweis zum Graph: Mermaid zeichnet den Hotfix-Branch ab dem aktuellen Commit. Gemeint ist ein Branch ab dem Tag
> `v1.2.0` (`git switch -c hotfix/1.2.1 v1.2.0`).

| Schritt | `main` | `hotfix/1.2.1` | staging | prod |
| --- | --- | --- | --- | --- |
| Ausgangslage | 1.3.0 + 1.4.0-Commits | – | v1.3.0 | v1.2.0 |
| Branch ab `v1.2.0`, Fix, Tag `v1.2.1` | unverändert | v1.2.1 | v1.3.0 | v1.2.0 |
| `v1.2.1` nach staging, abnehmen | unverändert | v1.2.1 | v1.2.1 | v1.2.0 |
| Freigabe, nach prod | unverändert | v1.2.1 | v1.2.1 | v1.2.1 |
| staging zurück auf 1.3.0, Fix per PR nach `main` | 1.3.0 + 1.4.0 + Fix | gelöscht | v1.3.0 | v1.2.1 |
| `v1.3.1` (mit Fix) statt `v1.3.0` abnehmen und befördern | v1.3.1 | – | v1.3.1 | v1.3.1 |

**Vergleich der Vorgehen:**

| | GitFlow | Trunk-based + kurze Hotfix-Branches |
| --- | --- | --- |
| Branches | `develop`, `main`, `release/*`, `hotfix/*`, `feature/*` | `main` + kurzlebige Feature- und Hotfix-Branches |
| Releases | aus `release/*`, Merge nach `main` und `develop` | Tag auf `main`, Hotfix-Tag auf `hotfix/*` |
| Vorteil | klare Trennung, parallele Release-Linien | einfach, passt zu unserem Prozess (Tag auf `main`, Branch-Schutz) |
| Nachteil | viele langlebige Branches, Merge-Aufwand, für eine Person zu schwer | Hotfix braucht Disziplin bei der Rückführung |

**Entscheidung:** Trunk-based mit kurzlebigen `hotfix/X.Y.Z`-Branches ab dem prod-Tag. Fix-Forward (Fix auf `main`
und neuer Release) nur, wenn `main` gerade releasefähig ist.

### Szenario D – Rollback oder Hotfix?

Nach der Promotion von `v1.4.0` auf prod tritt ein Fehler auf.

- **Rollback genügt**, wenn die vorherige prod-Version (`v1.3.x`) den Fehler nicht hat und die neue Version keine
  Daten verändert hat, die die alte nicht mehr versteht. **Hotfix nötig**, wenn der Fehler auch in der alten Version
  steckt, wenn eine wichtige Korrektur in 1.4.0 nicht zurückgenommen werden darf (z. B. Sicherheitslücke) oder wenn
  Daten migriert wurden.
- **Schneller:** der Rollback (ein Deploy-Lauf, ca. 20 s, siehe Test mit `9.9.9` in [deployment.md](deployment.md)).
  **Riskanter:** der Hotfix, weil neuer, noch nicht lange geprüfter Code nach prod geht. Ein Rollback bringt eine
  Version zurück, die schon auf prod lief.
- **Technisch:** Die Promotion wird mit der alten Version ausgelöst: Jar und Frontend-ZIP von `v1.3.x` aus dem
  GitHub-Release nach prod, Backend über SSM, Frontend mit `aws s3 sync` (mit `touch`, sonst bleiben gleich grosse
  Dateien stehen). Die Änderungserkennung vergleicht mit der laufenden Version auf prod und deployt deshalb, was
  sich gegenüber 1.4.0 unterscheidet; bei einem Rollback deployen wir immer beides. Danach Smoke-Test.
- **Mit gespeicherten Spielständen:** Hat 1.4.0 das Datenformat geändert, kann 1.3.x die neuen Daten eventuell nicht
  lesen. Dann braucht es vor dem Rollback ein Backup und eine Rückmigration, oder ein Rollback ist nicht möglich und
  nur ein Hotfix bleibt. Deshalb: Datenformate nur abwärtskompatibel ändern (erst lesen können, dann schreiben).

## 4. Unser Ablauf (verbindlich)

### 4.1 Promotion-Ablauf

```mermaid
flowchart LR
  D[dev: Commit auf Branch] -->|Push| CI[CI: Build, Unit, E2E, Coverage, PIT]
  CI --> E1{E1: Merge nach main?}
  E1 -->|PR grün + Review| M[main]
  M --> E2{E2: Release taggen?}
  E2 -->|Tag vX.Y.Z| R[Release-Workflow: Artefakte bauen, Testspiel, GitHub-Release als Pre-release]
  R --> E3{E3: nach staging?}
  E3 -->|automatisch| S[staging: Deploy + Smoke-Test]
  S --> A[Abnahme / Validierung auf staging]
  A --> E4{E4: Freigabe nach prod?}
  E4 -->|Required Reviewer im Environment prod| P[prod: Promote-Workflow, gleiche Artefakte, Smoke-Test]
  E4 -->|abgelehnt| X[Release als abgelehnt markiert]
```

- **Artefakt:** Jar + Prüfsumme und Frontend-ZIP aus dem GitHub-Release. Einmal gebaut, nie neu gebaut.
- **Auslöser:** Push (CI), Tag `v*` (Release + staging), manueller Promote-Workflow mit Freigabe (prod).
- **Status eines Release:** wird als **Pre-release** erstellt; nach bestandener Abnahme als „angenommen“ markiert
  (Pre-release entfernt); bei Ablehnung bleibt er Pre-release und erhält „ABGELEHNT“ im Titel. Details:
  [Testkonzept, Kapitel 10](testkonzept.md#10-freigabe-nach-prod).

### 4.2 Branching und Tagging

- Releases werden auf `main` getaggt: `vX.Y.Z`. Nur über PR mit grüner CI (Branch-Schutz).
- Hotfixes: Branch `hotfix/X.Y.Z` ab dem Tag, der auf prod läuft. Tag `vX.Y.Z` auf dem Hotfix-Branch.
- Rückführung: PR `hotfix/X.Y.Z` → `main` direkt nach der Promotion des Hotfix, inklusive CHANGELOG-Abschnitt.
  Der Hotfix-Branch wird danach gelöscht.
- Feature-Branches `feature/…`, `docs/…`, `chore/…` leben kurz und gehen per PR nach `main`.

### 4.3 Hotfix-Weg

```mermaid
flowchart TD
  F[Fehlerbericht von prod] --> K{Klasse kritisch oder hoch?}
  K -->|nein| N[normaler Weg über main und nächsten Release]
  K -->|ja| RB{Rollback möglich?}
  RB -->|ja| RO[Rollback auf letzte angenommene prod-Version]
  RO --> H
  RB -->|nein| H[Branch hotfix/X.Y.Z ab prod-Tag]
  H --> T[Fix + Test, CI grün, Tag vX.Y.Z auf Hotfix-Branch]
  T --> S[staging kurz auf Hotfix umbelegen, Smoke-Test + Kurzabnahme]
  S --> P[Freigabe, Promotion nach prod, Smoke-Test]
  P --> MB[PR hotfix/X.Y.Z nach main]
  MB --> ST[staging zurück auf den Release in Abnahme oder neuen Release mit Fix]
```

### 4.4 Rollback

- Zurückgesetzt wird nur auf eine Version, die **schon einmal auf prod lief und angenommen war**, nie auf einen
  abgelehnten Release.
- Mittel: derselbe Promote-Workflow mit der alten Version, Backend und Frontend immer beide.
- Wer darf und welche Freigabe nötig ist: [Testkonzept, Kapitel 11](testkonzept.md#11-rollback).

## 5. Verweis auf die Promotion-Bedingungen

Die Kriterien an E1–E4, die Fehlerklassen, die Freigaberegeln und die Bedingungen für Rollback stehen im
[Testkonzept](testkonzept.md), Kapitel 8–12. Dieses Dokument legt nur Umgebungen und Abläufe fest.
