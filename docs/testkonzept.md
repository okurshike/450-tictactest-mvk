# Testkonzept TicTacTest

**Version 2.1**, 2026-12-13

## Änderungshistorie

| Version | Datum | Änderung |
| --- | --- | --- |
| 1.0 | Modul 450, Auftrag Testkonzept | Erste Fassung ([Testkonzept.pdf](Testkonzept.pdf)): Testziele, Strategie, Struktur, Unit-Testfälle |
| 2.0 | 2026-12-10 | Auftrag 450-1: nach Markdown übertragen, IDs TZ-xx/TC-xx eingeführt, Testziele TZ-06 bis TZ-12 und neue Testfälle ergänzt, neue Kapitel 8–12: Tests pro Umgebung, Quality Gates, Fehlerklassen, Freigabe nach prod, Rollback, Kapazität |
| 2.1 | 2026-12-13 | Auftrag 450-2: Testziele TZ-U01–TZ-U06, Umgebungsprüfungen (8.2), Abnahme-Testsuite (10.3), Reflexion (13) |

Umgebungen, Promotion-Ablauf, Branching und Hotfix-Weg stehen in [environments.md](environments.md) und werden hier
nicht wiederholt. Die Entscheidungspunkte E1–E4 aus [environments.md, Kapitel 4.1](environments.md#41-promotion-ablauf)
sind hier die Gates **G1–G4**.

## 1. Testziele

| ID | Testziel | Beschreibung |
| --- | --- | --- |
| TZ-01 | Gewinnsituationen erkennen | `isWin()` erkennt horizontale, vertikale und diagonale Gewinnsituationen. |
| TZ-02 | Falsche Gewinner vermeiden | Boards ohne Gewinner liefern für CROSS und CIRCLE `false`. |
| TZ-03 | Ungültige Spielerkonfiguration erkennen | Dieselbe Spielerinstanz darf nicht für beide Seiten verwendet werden. |
| TZ-04 | Spielablauf prüfen | Spielabläufe sind reproduzierbar (zwei GreedyPlayer: CROSS gewinnt; PerfectPlayer verliert nie). |
| TZ-05 | Mehrere Boards prüfen | Parametrisierte Tests führen dieselbe Logik mit vielen Konstellationen aus. |
| TZ-06 | Eingaben in der Konsole | Ungültige oder besetzte Felder werden abgelehnt, das Spiel läuft weiter; Eingabeende bricht ohne Stacktrace ab. *(neu in 2.0)* |
| TZ-07 | Wirksamkeit der Tests | Die Tests decken den Code ab und finden eingebaute Fehler (Branch Coverage, Mutation Score). *(neu)* |
| TZ-08 | Richtiges Artefakt läuft | In einer Umgebung laufen genau Backend und Frontend des deployten Release, mit passender Konfiguration. *(neu)* |
| TZ-09 | Umgebung erfüllt die Matrix | Laufzeit, Versionen, Netzwerk und Konfiguration entsprechen [environments.md, Kapitel 2](environments.md#2-umgebungsmatrix). *(neu)* |
| TZ-10 | Sicherheit | Die Web-Konsole startet nur das Jar, keine Shell; keine Zugangsdaten in Repository, Logs oder öffentlichem Bucket. *(neu)* |
| TZ-11 | Bedienbarkeit und Akzeptanz | Neue Funktionen sind das, was gewünscht war, und werden im Browser verstanden. *(neu, Validierung)* |
| TZ-12 | Kapazität | prod verträgt die geforderte Zahl gleichzeitiger Partien (Kapitel 12). *(neu)* |

Testziele der Umgebungsprüfungen (TC-13, Kapitel 8.2), je eine Anforderung aus der
[Umgebungsmatrix](environments.md#2-umgebungsmatrix). Sie verfeinern TZ-09 und TZ-10:

| ID | Testziel | Gilt für |
| --- | --- | --- |
| TZ-U01 | Das Frontend verwendet Web-Konsole und Versionsabfrage **derselben** Umgebung (`config.js`). | staging, prod |
| TZ-U02 | `config.js` nennt die richtige Umgebung. | staging, prod |
| TZ-U03 | staging zeigt den Hinweis „STAGING“. | staging |
| TZ-U04 | prod zeigt keinen staging-Hinweis. | prod |
| TZ-U05 | Auf prod ist Port 22 von aussen nicht erreichbar. | prod |
| TZ-U06 | prod verrät keine internen Informationen: keine Server-Version im Header oder auf Fehlerseiten, keine Stacktraces, `/version` liefert nur die Versionsnummer. | prod |

## 2. Teststrategie

Automatisierte Unit-, Property- und E2E-Tests mit JUnit 5, AssertJ, jqwik und JUnit Pioneer (StdIo). Ab Version 2.0
kommen Smoke-Tests nach jedem Deployment, Umgebungsprüfungen (Auftrag 450-2), eine manuelle Abnahme auf staging und ein
geplanter Lasttest dazu (Kapitel 8).

| Testart | Zweck | Beispiel |
| --- | --- | --- |
| Positivtest | Erwartetes Verhalten | Winning Boards liefern `true` |
| Negativtest | Kein falscher Zustand | Non-winning Boards liefern `false` |
| Exception-Test | Reaktion auf falsche Verwendung | Gleiche Spielerinstanz → `IllegalArgumentException` |
| Parametrisierter Test | Gleiche Logik, viele Daten | `winningBoards()`, `nonWinningBoards()` |
| E2E-Test | Gebautes Jar über stdin/stdout | `./gradlew e2eTest` |
| Smoke-Test | Umgebung läuft, richtige Version | Prüfschritte in `deploy.yml` |
| Umgebungsprüfung | Umgebung erfüllt die Matrix | JUnit gegen staging/prod (Auftrag 450-2) |
| Abnahmetest | Validierung durch Menschen | Abnahmeprotokoll auf staging |
| Lasttest | Kapazität | k6 gegen staging (geplant, Kapitel 12) |

## 3. Teststruktur

Given-When-Then, wie in Version 1.0. Helper `greedyPlayer()` und Fixtures `winningBoards()`, `nonWinningBoards()`
halten die Testmethoden kurz.

## 4. Testfälle

| ID | Test | Testart | Testziel |
| --- | --- | --- | --- |
| TC-01 | `isWin_returnsTrueForWinningBoards` | Unit, parametrisiert | TZ-01, TZ-05 |
| TC-02 | `isWin_returnsFalseForNonWinningBoards` | Unit, parametrisiert | TZ-02, TZ-05 |
| TC-03 | `play_rejectsUsingSamePlayerForCrossAndCircle` | Unit, Exception | TZ-03 |
| TC-04 | `play_twoGreedyPlayers_resultsInCrossWinning` | Unit | TZ-04 |
| TC-05 | `isWin_onlyCompleteLineWins` | Unit, parametrisiert | TZ-01, TZ-02 |
| TC-06 | `play_rejectsMoveOutsideBoard`, `play_rejectsMoveOnOccupiedField` | Unit, Exception | TZ-06 |
| TC-07 | `PerfectPlayerTest.neverLoses_*`, Property-Tests (jqwik) | Unit, Property | TZ-04 |
| TC-08 | `TicTacToeE2ETest.humanWinsWithDiagonal`, `greedyWinsWithTopRow` | E2E | TZ-04, TZ-06 |
| TC-09 | `invalidInputIsRejectedAndGameContinues`, `occupiedFieldIsRejected` | E2E | TZ-06 |
| TC-10 | `endOfInputAbortsWithoutStackTrace` | E2E | TZ-06, TZ-10 |
| TC-11 | Testspiel im Release-Workflow (`4 8 2 6` → „winner is: CROSS“) | E2E des Release-Jar | TZ-04, TZ-08 |
| TC-12 | Smoke-Test nach Deployment: Frontend erreichbar, `version.txt` = X.Y.Z, `/version` = X.Y.Z in ≤ 2 min, Web-Konsole antwortet mit HTTP 200, `config.js` enthält `consoleUrl`, Jar spielt auf der Instanz ein Spiel | Smoke, automatisch | TZ-08 |
| TC-13 | Umgebungsprüfungen von aussen: Frontend zeigt auf das Backend derselben Umgebung, staging-Hinweis nur auf staging, Port 22 auf prod nicht erreichbar, keine Debug-Informationen auf prod | Umgebungsprüfung, JUnit (Auftrag 450-2) | TZ-09, TZ-10 |
| TC-14 | Abnahmetest auf staging nach Protokoll (Kapitel 10.3), abgelegt in `docs/abnahme/vX.Y.Z.md` | Abnahme, manuell | TZ-08, TZ-11 |
| TC-15 | Lasttest nach Kapitel 12 | Lasttest, geplant | TZ-12 |

## 5. Parametrisierte Testdaten

Wie in Version 1.0: `winningBoards()` mit horizontaler, diagonaler und vertikaler Reihe, `nonWinningBoards()` mit
einem vollen Board ohne Gewinner für CROSS und CIRCLE.

## 6. Erweiterungsmöglichkeiten

Weitere Konstellationen (alle Reihen und Spalten, beide Diagonalen, leeres und teilweise gefülltes Board) lassen sich
in den Fixtures ergänzen, ohne neue Testmethoden.

## 7. Erfolgskriterien

Alle Tests laufen automatisiert, liefern die erwarteten Ergebnisse, und `./gradlew build pitest` endet mit
`BUILD SUCCESSFUL`. Ab Version 2.0 gelten zusätzlich die Gates in Kapitel 9.

## 8. Tests pro Umgebung

Umgebungen und ihr Zweck: [environments.md, Kapitel 2](environments.md#2-umgebungsmatrix).

| | lokal / dev | CI | staging | prod |
| --- | --- | --- | --- | --- |
| **Teststufen und -arten** | Unit, Property, E2E (TC-01–TC-10), Ausprobieren in der lokalen Web-Konsole | Unit, Property, E2E, Coverage, Mutation (TC-01–TC-10), Testspiel mit Release-Jar (TC-11) | Smoke (TC-12), Umgebungsprüfungen (TC-13), Abnahme und Validierung (TC-14), Lasttest (TC-15) | Smoke nach jedem Deployment (TC-12), lesende Umgebungsprüfungen (TC-13, nur einzelne Verbindungen, kein Portscan) |
| **Bewusst nicht** | Smoke, Umgebungsprüfungen: keine echte Umgebung | Smoke, Abnahme, Last: CI-Umgebung ist kurzlebig und nicht prod-nah | Unit/E2E erneut: gleiches Artefakt, schon in CI geprüft | Lasttest, Abnahme, Tests mit Schreibzugriff, absichtlich kaputte Releases: würden echte Spielende treffen |
| **Wer, wie** | Entwicklerin, manuell gestartet | Pipeline, automatisch bei jedem Push/PR | Pipeline (Smoke, Umgebungsprüfung) automatisch; Tester, Product Owner, Beta-Tester manuell | Pipeline automatisch; Betrieb beobachtet |
| **Werkzeuge** | Gradle, JUnit 5, AssertJ, jqwik, JUnit Pioneer, ttyd, Browser | GitHub Actions (`ci.yml`, `coverage-gate.yml`, `docker-publish.yml`), JaCoCo, PIT | `deploy.yml` (curl, AWS CLI, SSM), JUnit für Umgebungsprüfungen, Abnahmeprotokoll (Markdown), k6 | `deploy.yml` mit Environment `prod`, curl, JUnit (lesend) |
| **Testdaten** | frei, Fixtures im Code | nur Fixtures im Code, nichts bleibt bestehen | nur künstliche Daten (z. B. Testspielende „qa-01“), dürfen jederzeit gelöscht werden; **keine echten Daten**, auch keine Kopie von prod ohne Anonymisierung | **keine Testdaten erzeugen**; Smoke-Tests nur lesend (Version abfragen). Müsste ein Test schreiben, dann mit markiertem Testkonto, das sofort wieder gelöscht wird und nicht in der Rangliste erscheint |

### 8.1 Fehler, die erst auf staging auffallen

Alle aus diesem Projekt, siehe [deployment.md](deployment.md):

1. **Unsichtbarer Konsolentext:** Der WebGL-Renderer von ttyd zeichnete den Text in einigen Browsern nicht. Unit- und
   E2E-Tests prüfen stdin/stdout, nie das Rendering im Browser.
2. **Frontend-Rollback lieferte die alte Version:** `aws s3 sync` übersprang `version.txt` (gleich gross, lokal älter).
   In CI gibt es keinen Bucket und kein `sync`.
3. **`config.js` oder CORS:** Ohne `config.js` aus OpenTofu oder ohne `Access-Control-Allow-Origin` in nginx zeigt das
   Frontend „Backend-Version: unbekannt“. CI kennt die zwei Origins (S3 und EC2) nicht.
4. **Laufzeit und Pakete:** CI baut mit Java 21, die Instanz hat Corretto 25 aus `user_data`. Ein falscher Paketname
   oder eine inkompatible Java-Version fällt erst beim Einrichten der Instanz auf.
5. **Speicher:** Viele gleichzeitige Spiele starten viele JVMs. Ein Speichermangel auf einer `t2.micro` zeigt sich nur
   in der echten Umgebung (Kapitel 12).

### 8.2 Umgebungsprüfungen (TC-13)

JUnit-Tests in `src/environmentTest`, eigener Gradle-Task, **nicht** Teil von `./gradlew test` oder `build`:

```sh
TARGET_ENVIRONMENT=prod FRONTEND_URL=http://… CONSOLE_URL=http://… ./gradlew environmentTest
```

- **Zielumgebung als Parameter:** Name und URLs kommen aus Umgebungsvariablen, in der Pipeline aus dem GitHub
  Environment. Fehlt eine, schlägt der Test fehl.
- **Nur für eine Umgebung:** TZ-U03 läuft nur auf staging, TZ-U04–TZ-U06 nur auf prod. In der anderen Umgebung werden
  sie mit `assumeTrue` übersprungen und im Report als *skipped* gezählt, nicht als bestanden.
- **Nicht invasiv:** nur GET-Anfragen und ein einzelner Verbindungsversuch auf Port 22, kein Login, kein Schreiben.
- **Timeout:** 5 s pro Verbindung, 30 s pro Test. Eine nicht erreichbare Umgebung lässt den Test scheitern.
- **Testziel im Report:** jeder Test trägt seine ID im `@DisplayName`, z. B. „TZ-U05: Auf prod ist Port 22 von aussen
  nicht erreichbar“.
- **Ergebnis:** Report unter `build/reports/tests/environmentTest`, in der Pipeline als Artefakt (Auftrag 324-3).

**Von aussen nicht prüfbar** und wie man es trotzdem absichert:

| Anforderung aus der Matrix | Warum nicht von aussen | Absicherung |
| --- | --- | --- |
| Java 25, ttyd 1.7.7, gleiche Pakete auf staging und prod | Versionen sind nur auf der Instanz sichtbar | beides aus derselben OpenTofu-Vorlage; Prüfung per SSM (`java -version`, `ttyd --version`) |
| ttyd lauscht nur auf `localhost`, Dienst läuft nicht als root | interne Prozesse und Sockets | systemd-Unit in der Vorlage; per SSM `ss -tlnp`, `ps -o user` |
| prod nicht löschbar, Bucket versioniert | AWS-Einstellung, keine HTTP-Antwort | `tofu plan` zeigt Abweichungen; `aws ec2 describe-instance-attribute`, `aws s3api get-bucket-versioning` |
| Deploy nach prod nur nach Freigabe | Regel in GitHub, nicht in der Umgebung | Required Reviewer im Environment `prod`, sichtbar in der Deployment-Historie |
| Port 22 auf staging nur für eine IP | der Test kennt die erlaubte IP nicht, vom Runner aus ist der Port sowieso zu | Security-Group-Regel in OpenTofu, `tofu plan` |

**Nachweis, dass eine verletzte Anforderung erkannt wird** (2026-12-13, prod): Port 22 in der Security Group von prod
kurz für die eigene IP geöffnet (`aws ec2 authorize-security-group-ingress`), Tests ausgeführt, Regel sofort wieder
entfernt (`revoke-security-group-ingress`).

| Zeit | Zustand von prod | TZ-U05 |
| --- | --- | --- |
| 20:40:10 | normal (nur Port 80) | bestanden |
| 20:40:24 | Port 22 für eine IP offen | **fehlgeschlagen**: „Port 22 ist offen“ |
| 20:40:32 | Regel entfernt | bestanden |

Es schlug genau der richtige Test fehl, die übrigen blieben unverändert.

**Befunde beim ersten Lauf** (2026-12-13, beide Umgebungen mit Release 1.7.0):

| Test | Umgebung | Befund | Klasse (Kapitel 9.1) | Massnahme |
| --- | --- | --- | --- | --- |
| TZ-U03 | staging | Frontend 1.7.0 enthält den STAGING-Hinweis noch nicht | gering | ist auf `main`, kommt mit dem nächsten Release |
| TZ-U06 | prod | Fehlerseiten und Header verraten Versionen: `Server: ttyd/1.7.7-40e79c7 (libwebsockets/4.3.3)`, `nginx/1.30.8` | mittel | **behoben 2026-12-14** (324-3): `server_tokens off`, `Upgrade` nur noch für `/ws`. Ursache: nginx leitete jeden `Upgrade`-Header weiter, eine Anfrage mit `Upgrade: h2c` (wie sie der Java-HttpClient sendet) ging direkt an ttyd. Vorlage `user_data.sh.tftpl` angepasst, laufende Instanzen per SSM; Test danach grün |

## 9. Quality Gates

Ein Gate prüft das **Eintrittskriterium** in die nächste Stufe. Das **Austrittskriterium** einer Stufe ist jeweils
das Eintrittskriterium des nächsten Gates plus die Austrittszeile in den Tabellen.

Spalte *Umsetzung in der Pipeline* (Auftrag 324-3): **technisch** = die Pipeline oder eine Einstellung erzwingt es, **organisatorisch** = nur durch Regeln und Personen.

### G1 – Commit → `main` (E1)

| # | Kriterium (überprüfbar) | TZ | Prüft | Auto/Mensch | Dokumentiert in | Wenn nicht erfüllt | Umsetzung in der Pipeline |
| --- | --- | --- | --- | --- | --- | --- | --- |
| G1.1 | `./gradlew build` grün: alle Unit- und E2E-Tests bestanden | TZ-01–TZ-06 | Pipeline (`ci.yml`) | auto | Check im PR, Test-Report als Artifact | Merge blockiert (Branch-Schutz) | technisch: `ci.yml` (Job `build`), Required Check im Ruleset von `main` |
| G1.2 | Branch Coverage ≥ 90 % | TZ-07 | Pipeline (JaCoCo-Gate im Build) | auto | JaCoCo-Report, PR-Check | Merge blockiert | technisch: JaCoCo-Regel in `build.gradle`, läuft in `build` |
| G1.3 | Branch Coverage des PR ≥ Branch Coverage von `main` | TZ-07 | Pipeline (`coverage-gate.yml`) | auto | Kommentar im PR | Merge blockiert; Ausnahme nur bei reinem Löschen von Code, bewilligt vom Reviewer im PR | technisch: `coverage-gate.yml` |
| G1.4 | Mutation Score ≥ 80 % | TZ-07 | Pipeline (PIT, `mutationThreshold = 80`) | auto | PIT-Report als Artifact | Merge blockiert | technisch: PIT in `build.gradle` (`mutationThreshold`) |
| G1.5 | Mindestens 1 Review-Approval durch eine andere Person | TZ-01–TZ-10 | Reviewer | Mensch: Verständlichkeit, Design und ob der Test das Richtige prüft, kann kein Werkzeug beurteilen | PR-Review | Merge blockiert | organisatorisch (Einzelperson: Required Approvals = 0, Kapitel 10.8) |
| G1.6 | Keine Zugangsdaten im Diff | TZ-10 | GitHub Secret Scanning / Push Protection | auto | Security-Tab | Push abgelehnt, Secret rotieren | technisch: GitHub Push Protection |

### G2 – `main` → Release-Tag (E2)

| # | Kriterium | TZ | Prüft | Auto/Mensch | Dokumentiert in | Wenn nicht erfüllt | Umsetzung in der Pipeline |
| --- | --- | --- | --- | --- | --- | --- | --- |
| G2.1 | Tag `vX.Y.Z` liegt auf `main` (Ausnahme Hotfix: auf `hotfix/X.Y.Z`, siehe [environments.md](environments.md#42-branching-und-tagging)) | TZ-08 | Release-Workflow | auto | Workflow-Log | Release bricht ab | technisch: `docker-publish.yml`, Job `build`, Schritt *Check release conditions* (`main` oder `hotfix/X.Y.Z`) |
| G2.2 | `version` in `build.gradle` = Tag ohne `v` | TZ-08 | Release-Workflow | auto | Workflow-Log | Release bricht ab | technisch: `docker-publish.yml`, *Check release conditions* |
| G2.3 | `CHANGELOG.md` hat den Abschnitt `[X.Y.Z]` | TZ-11 | Release-Workflow | auto | Workflow-Log | Release bricht ab | technisch: `docker-publish.yml`, *Check release conditions* |
| G2.4 | G1.1–G1.4 auf genau diesem Commit grün | TZ-01–TZ-07 | Release-Workflow (Build + Tests) | auto | Workflow-Log | Release bricht ab | technisch: `docker-publish.yml`, `./gradlew build` im Dev-Container-Image |
| G2.5 | Release-Jar spielt ein ganzes Spiel (TC-11) | TZ-04, TZ-08 | Release-Workflow | auto | Workflow-Log | Release bricht ab, kein GitHub-Release | technisch: `docker-publish.yml`, *Smoke test jar* |
| G2.6 | Release enthält Jar, `.sha256` und Frontend-ZIP; wird als **Pre-release** erstellt | TZ-08 | Release-Workflow | auto | GitHub-Release | Release unvollständig → kein Deployment | technisch: `docker-publish.yml`, `gh release create --prerelease` mit allen Assets |

### G3 – Release → staging (E3)

| # | Kriterium | TZ | Prüft | Auto/Mensch | Dokumentiert in | Wenn nicht erfüllt | Umsetzung in der Pipeline |
| --- | --- | --- | --- | --- | --- | --- | --- |
| G3.1 | G2 vollständig erfüllt (Release mit allen Assets vorhanden) | TZ-08 | Deploy-Workflow | auto | Workflow-Log | kein Deployment | technisch: `deploy.yml`, Job `gate`, Schritt *G3.1 Release complete* |
| G3.2 | AWS-Zugangsdaten für staging gültig | – | Deploy-Workflow (`sts get-caller-identity`) | auto | Workflow-Log | Workflow rot, nach Erneuerung von Hand nachdeployen | technisch: `deploy.yml`, Job `deploy`, *Check AWS credentials* |
| G3.3 | Smoke-Test TC-12 grün (alle Prüfungen aus Kapitel 4) | TZ-08 | Deploy-Workflow | auto | Workflow-Log | Deployment gilt als fehlgeschlagen; staging zurück auf letzte funktionierende Version; Fehler klassifizieren | technisch: `deploy.yml`, Job `deploy`, *Smoke test*; Rücksetzen auf die letzte Version von Hand (Deploy mit alter Version) |
| G3.4 | Umgebungsprüfungen TC-13 grün | TZ-09, TZ-10 | Pipeline (JUnit, Auftrag 450-2) | auto | Test-Report als Artifact | Abnahme beginnt nicht | technisch: `deploy.yml`, *Environment checks* (`./gradlew environmentTest`), Report als Artefakt |
| **Austritt staging** | Abnahmeprotokoll TC-14 vollständig ausgefüllt (Kapitel 10.3) | TZ-11 | Tester / Product Owner | Mensch | `docs/abnahme/vX.Y.Z.md`, verlinkt im GitHub-Release | Release bleibt Pre-release | organisatorisch: Protokoll von Hand; Annahme = Release von Hand von Pre-release auf Release setzen (`gh release edit --prerelease=false`), erst dann lässt G4.2 die Promotion zu |

### G4 – staging → prod (E4)

| # | Kriterium | TZ | Prüft | Auto/Mensch | Dokumentiert in | Wenn nicht erfüllt | Umsetzung in der Pipeline |
| --- | --- | --- | --- | --- | --- | --- | --- |
| G4.1 | G3.3 und G3.4 für **genau diese Version** grün, und staging läuft noch mit dieser Version | TZ-08, TZ-09 | Pipeline vor jedem prod-Deployment (vergleicht `/version` von staging mit der Eingabe) | auto | Workflow-Log | Promotion abgelehnt | technisch: `scripts/prod-gate.sh` im Job `gate`: staging meldet genau diese Version und das letzte staging-Deployment ist `success` |
| G4.2 | Release ist nicht abgelehnt (kein „ABGELEHNT“ im Titel) und als angenommen markiert (kein Pre-release mehr) | TZ-08 | Pipeline vor jedem prod-Deployment | auto | GitHub-Release | Promotion abgelehnt | technisch: `scripts/prod-gate.sh`: bricht ab bei Pre-release oder „ABGELEHNT“, auch bei Rollback und manuellem Deploy |
| G4.3 | Abnahmetest TC-14: alle Pflichtschritte bestanden, Entscheid „freigegeben“ oder „freigegeben mit Auflagen“ | TZ-08, TZ-11 | Tester | Mensch: Bedienung im Browser, Darstellung, Verständlichkeit | `docs/abnahme/vX.Y.Z.md` | keine Freigabe | teilweise: `prod-gate.sh` verlangt `docs/abnahme/vX.Y.Z.md` auf `main` und verlinkt es in der Zusammenfassung; Inhalt und Entscheid organisatorisch |
| G4.4 | Keine offenen Fehler der Klasse **kritisch** oder **hoch** für diese Version; **mittel** nur mit Ausnahme durch den Product Owner | TZ-01–TZ-11 | Tester, Product Owner | Mensch: Klassifizieren und Abwägen ist eine Einschätzung | GitHub Issues mit Label `severity:*` und Milestone vX.Y.Z | keine Freigabe | organisatorisch (Labels `severity:*`) |
| G4.5 | Validierungs-Rückmeldungen ausgewertet (PO-Abnahme, Beta-Feedback), keine offene Ablehnung | TZ-11 | Product Owner | Mensch: Validierung ist eine Einschätzung (Kapitel 10.1) | Abschnitt Validierung im Abnahmeprotokoll | keine Freigabe, Entscheid nach Kapitel 10.6 | organisatorisch |
| G4.6 | Freigabe durch eine berechtigte Person, die den Release weder erstellt noch abgenommen hat (Vier-Augen-Prinzip), höchstens 7 Tage alt | – | Required Reviewer im GitHub-Environment `prod` | Mensch: jemand muss die Verantwortung für den Entscheid übernehmen und die Ergebnisse von G4.1–G4.5 abwägen | Deployment-Historie des Environments | Promotion wartet oder läuft ab | technisch: Environment `prod` mit Required Reviewer, Deployments nur aus `main`; Vier-Augen-Prinzip und 7 Tage organisatorisch |
| **Austritt prod** | Smoke-Test TC-12 und Umgebungsprüfungen TC-13 auf prod grün | TZ-08, TZ-09 | Pipeline nach dem prod-Deployment | auto | Workflow-Log | sofortiger Rollback (Kapitel 11) | technisch: dieselben Schritte *Smoke test* und *Environment checks* im Job `deploy` mit Environment `prod`; Rollback von Hand (Kapitel 11) |

### 9.1 Fehlerklassifikation

| Klasse | Bedeutung | Beispiel TicTacTest | prod-Freigabe |
| --- | --- | --- | --- |
| **kritisch** | Sicherheit verletzt oder Dienst für alle unbrauchbar | Web-Konsole startet eine Shell; Jar startet nicht (Release `9.9.9`); `config.js` fehlt, kein Spiel möglich | **verhindert**, Rollback oder Hotfix sofort |
| **hoch** | Kernfunktion falsch, kein Workaround | falscher Gewinner erkannt; Zug auf besetztes Feld wird angenommen; Konsolentext unsichtbar in verbreiteten Browsern | **verhindert** |
| **mittel** | Funktion eingeschränkt, Workaround vorhanden | Footer zeigt „Backend-Version: unbekannt“, Spiel läuft aber; `^[[2` nach Sondertaste; Frontend zeigt nach Rollback die alte Version | nur mit dokumentierter Ausnahme des Product Owners |
| **gering** | kosmetisch | Tippfehler in den Regeln, Farbe leicht anders | erlaubt, Issue für später |

Ausnahmen bewilligt nur der Product Owner, schriftlich im Abnahmeprotokoll mit Begründung und Termin für die Korrektur.
Für kritisch und hoch gibt es keine Ausnahme.

## 10. Freigabe nach prod

### 10.1 Verifikation und Validierung

Bis staging wird vor allem **verifiziert** (G1–G3): Ist das Produkt richtig gebaut? Auf staging kommt die
**Validierung** dazu (G4.3, G4.5): Ist es das richtige Produkt?

### 10.2 Rollen (gedachtes Team mit 5–8 Personen)

| Rolle | Aufgabe bei der Promotion nach prod |
| --- | --- |
| Entwicklerin / Entwickler (2–3) | erstellt PR und Release, behebt Fehler, darf **nicht** den eigenen Release freigeben |
| Reviewer (eine andere Entwicklerin) | prüft PRs (G1.5) |
| Testerin / QA | führt Abnahmetest TC-14 durch, klassifiziert Fehler (G4.3, G4.4) |
| Product Owner | validiert neue Funktionen, wertet Beta-Feedback aus, entscheidet Ausnahmen und Konflikte (G4.4, G4.5) |
| Release-Verantwortliche/r (rotierend, nicht wer den Release erstellt hat) | erteilt die Freigabe im Environment `prod` (G4.6) |
| Betrieb | überwacht prod, löst Rollbacks aus, prüft nach Deployment und Rollback |
| Beta-Testerinnen und -Tester (extern) | spielen auf staging, geben Rückmeldung |

### 10.3 Abnahmetest TC-14 (Protokoll)

**Abnahme-Testsuite**, bei jeder Abnahme auf staging in Chrome und Firefox, Ergebnis je Schritt bestanden/nicht
bestanden:

| Schritt | Prüfung | Erwartet | Testziel |
| --- | --- | --- | --- |
| 1 | Seite öffnen, Footer und Kopf ansehen | Footer zeigt Backend X.Y.Z und Frontend X.Y.Z, Hinweis „STAGING“ sichtbar | TZ-08, TZ-U03 |
| 2 | Konsole ansehen | Brett ist sichtbar, Text lesbar (nicht nur beim Markieren) | TZ-11 |
| 3 | Eine Partie bis zum Ende spielen | Gewinner bzw. Unentschieden wird korrekt gemeldet | TZ-01, TZ-04 |
| 4 | `abc`, `9` und ein besetztes Feld eingeben | Eingabe wird abgelehnt, Spiel geht weiter | TZ-06 |
| 5 | Nach Spielende „Reconnect“ | neues Spiel startet | TZ-11 |
| 6 | Jede Änderung aus `CHANGELOG.md`, Abschnitt `[X.Y.Z]`, ausprobieren | sichtbar und entspricht der Anforderung | TZ-11 |
| 7 | Regeln auf der Seite mit dem Spiel vergleichen | Feldnummern 0–8 wie im Spiel, X beginnt, Text stimmt mit dem Verhalten überein | TZ-11 |
| 8 | Seite auf einem echten Handy öffnen und spielen (die Handy-Simulation der DevTools zeigte bei v1.8.0 eine leere Konsole, die es auf dem Gerät nicht gibt) | Regeln und Konsole bleiben lesbar und bedienbar | TZ-11 |

**Warum diese Auswahl:** Schritte 1, 3 und 4 wiederholen bewusst Kern-Testfälle (TC-08, TC-09), aber im Browser
und über die echte Kette S3 → nginx → ttyd → Jar, die keine automatisierte Prüfung als Ganzes abdeckt. Schritte 2, 5,
7 und 8 prüfen, was nur ein Mensch beurteilen kann: Darstellung, Lesbarkeit, ob Text und Spiel zusammenpassen. Das
ist die Lücke, durch die der unsichtbare Konsolentext (Kapitel 8.1) gerutscht ist. Schritt 6 ist die Validierung.
Nicht in der Suite: Gewinnerkennung in allen Varianten (TC-01, TC-05), Coverage und Mutation; das ist verifiziert
und ändert sich zwischen CI und staging nicht.

**Testprotokoll:** `docs/abnahme/vX.Y.Z.md` nach der [Vorlage](abnahme/vorlage.md), verlinkt im GitHub-Release.
Inhalt: Version, Umgebung, Datum, testende Person, Links auf die automatischen Gates (Workflow-Lauf, Testreports),
pro Schritt erwartetes und tatsächliches Ergebnis, gefundene Fehler mit Klasse, Freigabeentscheid (freigegeben /
freigegeben mit Auflagen / abgelehnt) mit Begründung.

### 10.4 Zuordnung der Kriterien von G4

| Kriterium | Verifikation oder Validierung | Wer prüft |
| --- | --- | --- |
| G4.1 Smoke und Umgebungsprüfung für diese Version | Verifikation | Pipeline |
| G4.2 Release-Status nicht abgelehnt | Verifikation | Pipeline |
| G4.3 Abnahmetest, Schritte 1–5 und 7 | Verifikation | Testerin |
| G4.3 Abnahmetest, Schritte 6 und 8 (entspricht der Anforderung, bedienbar) | Validierung | Product Owner |
| G4.4 Keine offenen Fehler kritisch/hoch | Verifikation (Fehler gegen Spezifikation) | Testerin, PO bei Ausnahmen |
| G4.5 Validierungs-Rückmeldungen | Validierung | Product Owner |
| G4.6 Freigabe | weder noch: Entscheid auf Basis von G4.1–G4.5 | Release-Verantwortliche/r |

### 10.5 Validierungen auf staging

| Validierung | Wer | Dauer | Rückmeldung ins Team |
| --- | --- | --- | --- |
| Abnahme neuer Funktionen | Product Owner | 1 Tag | Schritt 6 und Abschnitt Validierung im Abnahmeprotokoll |
| Dogfooding | ganzes Team spielt die neue Version | 2–3 Tage | GitHub Issue mit Label `dogfooding` |
| Beta-Test | 5–10 ausgewählte Spielende | 3–5 Tage | kurzes Formular (Verständlich? Schwierigkeit? Fehler?), PO überträgt in Issues mit Label `beta-feedback` |
| Usability-Kurztest | 2 Personen, die TicTacTest nicht kennen, werden beobachtet | 30 min je Person | Notizen im Abschnitt Validierung des Abnahmeprotokolls |

### 10.6 Freigabe

- **Wer:** die oder der Release-Verantwortliche, eingetragen als Required Reviewer im GitHub-Environment `prod`, mit
  „Prevent self-review“. Wer den Release erstellt oder abgenommen hat, darf ihn **nicht** freigeben
  (Vier-Augen-Prinzip): sonst prüft niemand die Abnahme selbst.
- **Grundlage:** G4.1–G4.5: Workflow-Ergebnisse, Abnahmeprotokoll, offene Issues nach Klasse, Validierungs-Rückmeldungen.
- **Gültigkeit:** 7 Tage, und nur solange staging unverändert diese Version hat und keine neuen Fehler der Klasse
  kritisch/hoch gemeldet wurden. Vergehen mehr als 7 Tage oder ändert sich staging, werden G4.1 (Smoke) und
  Schritte 1–3 von TC-14 wiederholt und neu freigegeben.
- **Konflikt (Verifikation grün, Beta-Tester finden die Bedienung verwirrend):** Der Release darf nicht automatisch
  nach prod. Der Product Owner entscheidet: Die Verwirrung wird als Fehler klassifiziert (meist **mittel**). Er kann
  den Release mit dokumentierter Ausnahme und Folge-Issue freigeben lassen (z. B. wenn er eine wichtige Korrektur
  enthält) oder ihn ablehnen und eine verbesserte Version verlangen.

### 10.7 Abgelehnter Release

- Ein Release, der auf staging durchfällt, bleibt **Pre-release** und bekommt „ABGELEHNT“ in den Titel, mit Verweis
  auf das Abnahmeprotokoll. Er wird nie gelöscht, damit nachvollziehbar bleibt, warum er nicht auf prod kam.
- **Er gelangt nie nach prod:** Jedes Deployment nach prod, auch ein manuelles Re-Deploy oder ein Rollback mit
  `deploy.yml`, prüft vorher G4.2 und bricht bei Pre-release oder „ABGELEHNT“ ab. Zusätzlich wartet jeder Job mit
  `environment: prod` auf die Freigabe (Required Reviewer). Auch ein Rollback darf keinen abgelehnten Release als Ziel
  haben (Kapitel 11).
- Die Korrektur kommt mit dem nächsten Release (Szenario B in [environments.md](environments.md#szenario-b--abgelehnter-release)).

### 10.8 Unsere Realität als Einzelperson

- **Umsetzbar:** alle automatischen Kriterien (G1–G3, G4.1, G4.2), Abnahmeprotokoll, Fehlerklassen mit Labels,
  Environment `prod` mit Required Reviewer, Release-Status Pre-release/angenommen/abgelehnt.
- **Nicht umsetzbar:** echtes Vier-Augen-Prinzip, unabhängiger Review, Beta-Test, Usability-Test mit fremden Personen.
- **Was verloren geht:** Wer entwickelt, abnimmt und freigibt, prüft mit denselben Annahmen und übersieht dieselben
  Fehler (Betriebsblindheit). Niemand hinterfragt eine Ausnahme.
- **Wie ich damit umgehe:** Die Freigabe erfolgt frühestens am Tag nach der Abnahme, anhand des schriftlichen
  Protokolls. Abnahme in zwei Browsern. Mitschülerinnen oder Mitschüler bitte ich, als Beta-Tester eine Partie zu
  spielen. Die Required-Reviewer-Regel richte ich trotzdem ein, damit der Ablauf stimmt; mich selbst trage ich als
  einzige Freigabeperson ein und dokumentiere das als bewusste Abweichung.

## 11. Rollback

- **Bedingungen:** nicht dieselben wie bei einer Promotion. Ein Rollback geht auf eine Version zurück, die bereits
  abgenommen war und auf prod lief. Deshalb entfallen Abnahme (G4.3) und Validierung (G4.5).
- **Wer darf auslösen:** Betrieb oder die diensthabende Entwicklerin. Die Freigabe im Environment `prod` ist technisch
  immer nötig. Bei einem Fehler der Klasse **kritisch** darf sie die auslösende Person sofort selbst erteilen (Zeit ist
  wichtiger), der Product Owner wird innerhalb von 1 Stunde informiert und der Rollback im Incident-Issue begründet.
  Bei **hoch** gibt eine zweite Person frei.
- **Erlaubte Zielversionen:** nur Releases, die (1) als angenommen markiert sind, (2) schon auf prod liefen und
  (3) vom gemeldeten Fehler nicht betroffen sind. Nie ein abgelehnter Release, nie eine Version, die nur auf staging
  war. Bei gespeicherten Daten zusätzlich: die Zielversion kann das aktuelle Datenformat lesen.
- **Prüfung danach:** Smoke-Test TC-12 und Umgebungsprüfungen TC-13 auf prod (beide Versionen = Zielversion), eine Partie im
  Browser bis zum Gewinn (TC-14, Schritte 1–3), danach 30 Minuten `/version` beobachten. Erst dann gilt der Rollback
  als abgeschlossen. Der Release, von dem zurückgesetzt wurde, wird als abgelehnt markiert.

## 12. Kapazität (theoretisch)

### 12.1 Anforderung

**prod muss 10 gleichzeitige Partien tragen; bei 10 aktiven Partien erscheint das Spielbrett nach dem Öffnen der
Seite in höchstens 3 s (95. Perzentil); die 11. Verbindung wird abgewiesen, ohne laufende Partien zu stören.**

Begründung: TicTacTest ist ein Klassenprojekt, realistisch spielen eine Klasse (≈ 20 Personen) nicht alle gleichzeitig.
10 deckt eine halbe Klasse ab und passt zur Abschätzung unten. 3 s ist die Zeit, bis zu der Spielende eine Wartezeit
als „lädt noch“ akzeptieren; ein JVM-Start dauert etwa 1 s.

### 12.2 Abschätzung

| Angabe | Wert | Quelle |
| --- | --- | --- |
| RAM der Instanz | 1 GiB (`t2.micro`) | AWS-Dokumentation zu Instanztypen, `infra/modules/tictactest/variables.tf` |
| Betriebssystem, nginx, ttyd, SSM-Agent | ≈ 250 MB | `free -m` auf der Instanz ohne Spiele |
| Speicher pro Partie (JVM mit `-Xmx32m -XX:+UseSerialGC`) | ≈ 42 MB belegt, ≈ 63 MB reserviert | Messung in [webkonsole.md](webkonsole.md#speicher-wie-viele-spiele-passen-in-1-gb), auf der Instanz mit `ps -o rss` |

750 MB / 63 MB ≈ **11 Partien** sicher. Deshalb `--max-clients 10` in der systemd-Unit. Ohne Heap-Grenze könnte jede
JVM bis 256 MB nehmen: dann nur 2–3 Partien.

### 12.3 Lasttest TC-15

- **Umgebung:** staging, mit derselben Instanzgrösse wie prod. Nicht auf prod: Der Test füllt absichtlich den Speicher
  und würde echte Spielende rauswerfen oder die Instanz zum Absturz bringen.
- **Werkzeug:** **k6** (Grafana) mit WebSocket-Unterstützung (`k6/ws`): Skript in JavaScript, öffnet die ttyd-WebSocket
  `/ws`, wartet auf „where to put“, sendet Züge. Alternative: **Artillery** mit WebSocket-Engine.
- **Szenario:** Anstieg von 0 auf 10 virtuelle Spielende in 2 min, 10 min halten (jede/r spielt Partien in Schleife
  mit 2 s Denkzeit pro Zug), dann 2 min auf 15 erhöhen (Überlast), Abbau.
- **Gemessen:** Zeit vom Verbindungsaufbau bis zur Aufforderung „where to put“, Anteil fehlgeschlagener Verbindungen,
  freier Speicher und RSS der JVMs (`free -m`, `ps` per SSM alle 10 s, oder CloudWatch-Agent), OOM-Ereignisse im
  Journal, Antwortzeit von `/version`.
- **Bestanden:** bei 10 Spielenden alle Partien erfolgreich, p95 Startzeit ≤ 3 s, freier Speicher ≥ 100 MB, kein OOM;
  bei 15 werden die Verbindungen 11–15 abgewiesen und die 10 laufenden Partien laufen weiter.
- **Abbruch:** freier Speicher < 50 MB, mehr als 5 % Fehler bei ≤ 10 Spielenden, oder `/version` antwortet nicht mehr.

### 12.4 Aussagekraft, wenn staging kleiner ist

Ein Lasttest auf einer kleineren staging-Instanz zeigt den Speicher **pro Partie** und das Verhalten an der Grenze,
aber nicht die absolute Zahl für prod. Die Zahl für prod lässt sich hochrechnen (freier RAM / Speicher pro Partie),
muss aber mit einem kurzen Test nach dem Aufbau von prod bestätigt werden, z. B. in einem Wartungsfenster. Deshalb
fordert die Matrix gleiche Instanzgrösse für staging und prod.

### 12.5 Verhalten bei Überlast

- **Heute:** ttyd weist ab der 11. Verbindung ab (`--max-clients 10`), das iframe zeigt dann nur einen Verbindungsfehler.
  Ohne diese Grenze würden weitere JVMs starten, bis der Linux-OOM-Killer Prozesse beendet: laufende Partien brechen ab,
  im schlimmsten Fall auch nginx, dann ist die Seite für alle weg.
- **Wünschenswert:** eine verständliche Meldung im Frontend („Alle Plätze belegt, bitte in einer Minute erneut
  versuchen“), laufende Partien bleiben unberührt, und die Auslastung wird überwacht. Bei regelmässiger Überlast:
  grössere Instanz oder mehrere Instanzen hinter einem Load Balancer.

## 13. Reflexion Umgebungsprüfungen und Abnahme (Auftrag 450-2)

### 13.1 Wer sollte die Abnahme durchführen?

Nicht die Person, die den Release gebaut hat. Wer entwickelt, testet mit denselben Annahmen, mit denen der Code
geschrieben wurde, und übersieht deshalb genau die Fehler, die der Code hat. Geeignet ist die Testerin aus dem Team
(Schritte 1–5 und 7, Verifikation) und der Product Owner (Schritte 6 und 8, Validierung), weil er weiss, was die
Änderung bewirken soll. Bei mir als Einzelperson ist das nicht möglich, die Ausgleichsmassnahmen stehen in 10.8.

### 13.2 Risiken von Tests auf prod und wo die Grenze liegt

- **Risiken:** Tests belegen Plätze echter Spielender (`--max-clients 10`), können Fehler auslösen, die echte Partien
  abbrechen, und erzeugen Einträge in Logs und Statistik, die man nicht von echten Zugriffen unterscheiden kann.
  Ein falsch gebauter Test kann etwas verändern (z. B. Dateien im Bucket überschreiben).
- **Grenze:** Auf prod nur lesen. Erlaubt sind GET-Anfragen, ein einzelner Verbindungsversuch auf einen Port und eine
  kurze Partie nach einem Deployment oder Rollback (TC-12, TC-13, TC-14 Schritte 1–3). Nicht erlaubt sind Last- und
  Überlasttests (TC-15), Schreibzugriffe und Tests, die Konfiguration ändern.
- **Ausnahme Nachweis Port 22 (8.2):** Dafür habe ich die Security Group von prod kurz geändert. Das war eine bewusste,
  einmalige Ausnahme: nur für meine eigene IP, weniger als eine Minute offen, danach geprüft, dass nur Port 80 übrig
  ist. In einem echten Betrieb würde man das auf staging oder einer Kopie von prod machen.

### 13.3 Aufwand

<!-- nach den Abnahmen ausfüllen: Dauer pro Abnahme, Vergleich mit den automatischen Tests -->

| Tätigkeit | Dauer |
| --- | --- |
| Umgebungsprüfungen automatisch (`./gradlew environmentTest`) | < 1 min pro Umgebung |
| Abnahme v1.7.0 (manuell, TC-14) | ca. 10 min |
| Abnahme v1.8.0, abgelehnt (manuell, TC-14, inkl. echtes Handy) | ca. 20 min |
