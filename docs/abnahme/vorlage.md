# Abnahmeprotokoll vX.Y.Z

| | |
| --- | --- |
| Release | [vX.Y.Z](https://github.com/okurshike/450-tictactest-mvk/releases/tag/vX.Y.Z) |
| Umgebung | staging (`FRONTEND_URL` aus dem GitHub Environment `staging`) |
| Datum | JJJJ-MM-TT |
| Testende Person | |
| Browser | Chrome …, Firefox … |
| Dauer | … min |

## Automatische Gates

| Gate | Ergebnis | Nachweis |
| --- | --- | --- |
| G2 Release-Workflow | | Link zum Workflow-Lauf |
| G3.3 Smoke-Test | | Link zum Deploy-Lauf |
| G3.4 Umgebungsprüfungen | | Testreport (Artefakt) |

## Testfälle (TC-14, [Testkonzept 10.3](../testkonzept.md#103-abnahmetest-tc-14-protokoll))

| Schritt | Testziel | Erwartet | Tatsächlich | Ergebnis |
| --- | --- | --- | --- | --- |
| 1 | TZ-08, TZ-U03 | Footer zeigt Backend und Frontend X.Y.Z, Hinweis „STAGING“ sichtbar | | |
| 2 | TZ-11 | Brett sichtbar, Text lesbar | | |
| 3 | TZ-01, TZ-04 | Gewinner bzw. Unentschieden korrekt gemeldet | | |
| 4 | TZ-06 | `abc`, `9`, besetztes Feld abgelehnt, Spiel geht weiter | | |
| 5 | TZ-11 | Reconnect startet neues Spiel | | |
| 6 | TZ-11 | Änderungen aus `CHANGELOG.md` `[X.Y.Z]` sichtbar und wie gewünscht | | |
| 7 | TZ-11 | Regeln stimmen mit dem Spiel überein (Felder 0–8, X beginnt) | | |
| 8 | TZ-11 | auf Handybreite lesbar und bedienbar | | |

## Gefundene Fehler

| Nr. | Beschreibung | Klasse ([9.1](../testkonzept.md#91-fehlerklassifikation)) |
| --- | --- | --- |
| | | |

## Validierung

Rückmeldungen (Product Owner, Beta-Test):

## Freigabeentscheid

**freigegeben / freigegeben mit Auflagen / abgelehnt**

Begründung:
