# Journal

Neueste Einträge oben. Format siehe [README](README.md#journal-eintrag).

## 2026-12-13: ±8 g und Absprunggeschwindigkeit von `main` übernommen

**Was:** `main` (mit PR #25 `feat/jump-takeoff-speed`) erneut in `feat/step-counter` gemergt. Damit liest auch dieser Branch die IMU mit ±8 g (gepatchtes `open_earable_flutter` unter `open_wearable/third_party/`) und schätzt die Sprunghöhe zusätzlich über die Absprunggeschwindigkeit (`heuristic-4`). Konflikte gelöst: Die Sprungerkennung bekommt `vertical`/`saturated`, aufgefüllte Datenlücken setzen sie weiter zurück. Signalanzeige „Sensor range exceeded“ bzw. „Hard impact“ statt „Impact clipped“. Export enthält `runModel` und `takeoffModel`.

**Warum:** Die Earables der Gruppe laufen jetzt mit ±8 g. Ohne den Patch kämen alle Beschleunigungen im Lauf- und Schrittzähler-Code viermal zu klein an.

**Ergebnis:** `flutter analyze` ohne Fehler (4 alte Hinweise zu fehlenden Kommas), alle 288 Tests bestehen.

**Offen:** Schwellen für Schritte und Laufen (z. B. Flugphase |a| < 3,5 m/s²) mit ±8-g-Aufnahmen nachprüfen. Sie stammen aus ±2-g-Aufnahmen, Spitzen waren dort abgeschnitten.

## 2026-12-13: Laufen mit `main` zusammengeführt (eine Session pro Aktivität)

**Was:** `main` in `feat/step-counter` gemergt. Auf `main` startet jetzt jede Aktivität (Steps, Squats, Push-ups, Jump test) eine eigene Session, Übungen innerhalb einer Schritt-Session gibt es nicht mehr. Der Lauf ist deshalb Teil der Session „Steps“: Die Karte „Running“ steht in der Live-Ansicht dieser Session, das Ende der Session beendet auch den Lauf. Übernommen von beiden Seiten: Auffüllen von Datenlücken und Kalibrierung über kurze Lücken (Lauf) sowie die neue Sprungerkennung mit `armed`/`gravity` (main). Bildschirm bleibt während jeder Session an.

**Warum:** `main` hatte 13 neue Commits mit Konflikten in 10 Dateien. Merge statt Rebase auf Wunsch des Teams, damit die Konflikte nur einmal gelöst werden.

**Ergebnis:** `flutter analyze` ohne Fehler (4 Hinweise zu fehlenden Kommas, schon auf `main`), alle 281 Tests bestehen. Angepasst: Lauf-Tests starten jetzt eine Session „Steps“ statt `start()`, der Test „Übungen während eines Laufs gesperrt“ prüft jetzt, dass keine andere Aktivität startet. Replay der Treppenaufnahme unverändert (111 Schritte, 0 s Laufen).

**Offen:** Live-Test des neuen Ablaufs auf dem Gerät.


## 2026-12-11: Absprung-Höhe auf dieselbe 40-ms-Regel wie die Flugzeit umgestellt

**Was:** Die Absprunggeschwindigkeit wird jetzt bis zur Freifall-Unterschreitung integriert. Danach wird wie bei der Flugzeit-Methode der 40-ms-Offset abgezogen: `v − g · 0,02`. Vorher lief die Integration 40 ms weiter. Das zog `g · 0,04` ab, und die Absprung-Höhe lag dadurch für denselben Sprung rund 4 cm zu tief. Details: [algorithmen/sprunghoehe.md](algorithmen/sprunghoehe.md#erste-session-mit-8-g-09122026).

**Warum:** Aufgefallen in der ersten Session mit ±8 g (09.12., 1 Person, OpenEarable-CBE6, 7 Sprünge, keine Referenz). Bei Sprung 6 passt die Geschwindigkeit an der Freifall-Unterschreitung (2,20 m/s) gut zur rohen Flugzeit (0,434 s, also 2,13 m/s). Die alte Formel machte daraus trotzdem 15,3 statt 19,0 cm. Export jetzt `algorithmVersion: heuristic-4`. Der synthetische Test war auf die alte Formel abgestimmt und ist jetzt physikalisch konsistent gebaut.

**Ergebnis:** Replay der Session: Sprung 6 jetzt 20,5 statt 15,3 cm (Flugzeit 19,0 cm). Sprung 2 und 7 bleiben markiert (1,8 bzw. 5,0 cm gegenüber 13,4 bzw. 10,9 cm). Die Messbereichsumstellung ist für CBE6 bestätigt: Spitzen bis 4,3 g, nichts abgeschnitten.

**Offen:** Nach dem Abdruck bleibt der Kopf oft noch 0,1–0,3 s bei 0,3–0,5 g, bevor die Freifall-Schwelle erreicht wird. Dabei geht in der Integration Geschwindigkeit verloren. Das erst mit Video-Referenz angehen. Nur vor 3 von 7 Sprüngen gab es eine Ruhephase.


## 2026-12-03: Gehen–Laufen–Gehen mit zwei Personen

**Was:** Zwei Personen sind nach „Start run“ 15 s gegangen, 15 s gelaufen und danach weitergegangen (Aufnahmen vom 29.11.). Beide Läufe im Replay gerechnet und im Stil des 10,6-km-Laufs gezeichnet. Details in [laufen.md](algorithmen/laufen.md#auswertung-03122026-gehenlaufengehen-mit-zwei-personen).

**Warum:** Erster Test mit weiteren Personen nach den Korrekturen von Beginn und Ende des Laufens.

**Ergebnis:** 2 Personen, 100 Hz, keine Referenz, Vergleich aus den Flugphasen. Laufen bei beiden genau auf den Flugphasen erkannt (11,9 und 13,0 s), sonst 0 s Laufen. Gehen vorher wird ganz abgeschnitten, am Ende bleiben 2,9 bzw. 1,7 s Gehen (5-s-Abschnitte). Im Laufen fehlen keine Schritte, nach dem Wechsel auf Gehen 6 bzw. 4. Abbildungen lokal.

**Offen:** Schritte direkt nach dem Wechsel auf Gehen, Referenzmessung, mehr Personen.


## 2026-12-01: IMU auf ±8 g, Absprunggeschwindigkeit als Gegenprobe zur Sprunghöhe

**Was:** Der Lehrstuhl hat die Firmware unserer Earables von ±2 g auf ±8 g umgestellt. Die App schätzt jetzt zusätzlich zur Flugzeit die Absprunggeschwindigkeit: Sie integriert die vertikale Beschleunigung von der letzten Ruhephase bis zum Abheben der Zehen und rechnet `h = v²/2g`. Weichen beide Höhen mehr als 5 cm bzw. 30 % voneinander ab, markiert die App den Sprung („legs tucked?“ bzw. „early landing?“). Export: `algorithmVersion: heuristic-3` mit `takeoffSpeed`, `takeoffHeightCm` und `consistent` pro Sprung. Details: [algorithmen/sprunghoehe.md](algorithmen/sprunghoehe.md#gegenprobe-über-die-absprunggeschwindigkeit-01122026).

**Warum:** Wer die Beine anzieht oder mit gebeugten Knien landet, verlängert die Flugzeit, ohne höher zu springen (bis 15 cm Fehler am 13.11.). Die Absprunggeschwindigkeit hängt davon nicht ab. Mit ±2 g war der Abdruck aber fast immer abgeschnitten, deshalb erst jetzt.

**Verworfen:** Die Absprung-Höhe gleich als Hauptwert anzeigen. Ohne Video-Vergleich mit ±8 g ist ihre Genauigkeit unbekannt, die Flugzeit-Höhe ist geprüft (MAE 2,2 cm). Den Scheitelpunkt aus den IMU-Daten ablesen und die Steigzeit verdoppeln: Im Flug misst der Sensor durchgehend etwa 0 g, der Scheitelpunkt ist im Signal nicht zu sehen.

**Ergebnis:** Synthetische Tests grün (Geschwindigkeit auf 0,08 m/s genau, Markierung bei längerer Flugzeit, keine Schätzung bei abgeschnittenem Abdruck oder ohne Ruhephase). Replay alter ±2-g-Aufnahmen (1 Person): Ruhephase vor 10 von 15 Sprüngen mit Pause, aber nur vor 5 von 13 in einer schnellen Sprungfolge. Für die Genauigkeit gibt es noch keine Aussage.

**App-Seite:** `open_earable_flutter` 2.5.0 dekodiert das kompakte IMU-Format fest mit ±2 g. Das Paket liegt deshalb gepatcht unter `open_wearable/third_party/` und ist per `dependency_overrides` eingebunden. Verworfen: ein Fork auf GitHub (zusätzliches öffentliches Repo) und ein Faktor 4 nur im Activity Tracker (Sensoransicht und Recorder wären falsch geblieben). Folge: Earables mit Standard-Firmware zeigen in unserer App viermal zu große Werte.

**Offen:** Am Gerät mit ±8 g nachtesten (in Ruhe ca. 9,8 m/s²). Danach erste Video-Session mit ±8 g, Toleranz festlegen, ein paar Sprünge absichtlich mit angezogenen Beinen.

## 2026-11-25: Ende des Laufens korrigiert

**Was:** Bei jedem Wechsel auf Gehen werden die Gehschritte und die Zeit seit der letzten Flugphase von Laufen auf Gehen umgebucht. Danach gilt Gehen bis zur nächsten Flugphase. `run_walking_patches.py` bildet das nach und prüft es weiter Sample für Sample gegen die App. Details in [laufen.md](algorithmen/laufen.md#änderung-25112026-ende-des-laufens).

**Warum:** Gehpausen von 5–6 s waren zu 71 % Laufen, weil der Wechsel erst nach etwa 4 s erkannt wird. Verworfen: kürzeres Fenster.

**Ergebnis:** Replay (eine Person, 100 Hz): die fünf vollen Gehpausen vollständig Gehen (vorher 8,2 von 28,3 s), dafür im durchgehend gelaufenen 10,6-km-Lauf 6 → 12 s als Gehen (Garmin: 0 s). `flutter analyze` ohne Befund, alle 269 Tests bestehen. Abbildungen lokal.

**Offen:** Live-Test, „Walking breaks“ der Zusammenfassung (2 von 5 gefunden).


## 2026-11-25: Drei kurze Läufe ausgewertet, Gehpausen von 5 s gehen verloren

**Was:** Drei Läufe vom 24.11. (Gehen–Laufen–Gehen–Anderes, langsames Laufen, 5-s-Wechsel) mit allen Algorithmen im Replay gerechnet und im Stil des 10,6-km-Laufs gezeichnet. `run_walking_patches.py` zeichnet jetzt auch Läufe ohne Garmin-Datei (`-`, `--run`, `--title`). Details in [laufen.md](algorithmen/laufen.md#auswertung-25112026-kurze-wechsel-zwischen-laufen-und-gehen).

**Warum:** Das Verhalten bei kurzen Wechseln war bisher nur simuliert. Das Skript erweitert statt kopiert, damit es eine Fassung der Prüfung gegen die App gibt.

**Ergebnis:** Eine Person, 100 Hz, keine Referenz, Vergleich aus den Flugphasen. Laufen wird fast vollständig gefunden (14,6 von 14,6 s, 57,3 von 57,3 s, 48,5 von 49,2 s). Von fünf Gehpausen mit 5–6 s sind nur 8,2 von 28,3 s als Gehen erkannt. Die meisten fehlenden Schritte liegen nach dem Wechsel auf Gehen. Push-up- und Sprungdetektor ohne falsche Treffer, Kniebeugen-Detektor mit einem beim Loslaufen.

**Offen:** Schnelleres Ende des Laufens, ohne den 10,6-km-Lauf zu verschlechtern. Schritte mit echter Referenz.


## 2026-11-24: Schrittzähler nicht mehr im halben Takt

**Was:** Ein als Ausreißer übersprungener Peak zählt nach, wenn er zwischen zwei Flugphasen liegt. Details in [schrittzaehler.md](algorithmen/schrittzaehler.md#änderung-24112026-kein-halber-takt-beim-loslaufen).

**Warum:** Nach dem Gehen passte nur jeder zweite Laufschritt zur Kadenz, der Schrittzähler blieb bis zu 10 s im halben Takt. Verworfen: größere Toleranz, Umschalten ohne Flugphase.

**Ergebnis:** Replay des 10,6-km-Laufs (eine Person, 100 Hz): 36 statt 20 Schritte beim Loslaufen, bei 36 Flugphasen. Aufnahmen vom 18.11. unverändert. `flutter analyze` ohne Befund, alle 266 Tests bestehen.

**Offen:** Live-Test, langsames Joggen ohne deutliche Flugphase.


## 2026-11-24: Beginn des Laufens korrigiert

**Was:** Zusammen bestätigte Schritte brauchen je eine eigene Flugphase. Bei jedem Wechsel von Gehen auf Laufen wird die Aufzeichnung bis zur ersten Flugphase davor korrigiert. Details in [laufen.md](algorithmen/laufen.md#änderung-24112026-beginn-des-laufens).

**Warum:** Im 10,6-km-Lauf machte eine einzelne Bewegung vor dem Lauf drei Laufschritte, der Zuschnitt begann dadurch etwa 40 s zu früh. Die ersten Laufsekunden fehlten. Verworfen: Rückblick auf 1,0 s begrenzen, Intervall aufteilen, kürzeres Fenster.

**Ergebnis:** Replay (eine Person, 100 Hz, Garmin als Referenz): Dauer 4850 → 4810 s (Garmin 4809 s), als Gehen erkannt 22 → 6 s, 13 172 Schritte (Garmin 13 160). `flutter analyze` ohne Befund, alle 264 Tests bestehen.

**Offen:** Schrittzähler zählt beim Übergang vom Gehen zum Laufen zeitweise nur jeden zweiten Schritt (behoben, siehe vorheriger Eintrag). Live-Test.


## 2026-11-24: Datenlücken im Lauf auffüllen

**Was:** Während eines Laufs werden Lücken bis 0,6 s linear aufgefüllt, längere zählen nicht zum Lauf und werden als „Data missing due to connection issues“ angezeigt. Neu: `RunGapFiller`, Spalte `missing_s`, Replay-Option `--no-gap-fill`; `run_walking_patches.py` markiert aufgefüllte Lücken. Sprünge und Liegestütze unverändert. Details in [laufen.md](algorithmen/laufen.md#änderung-24112026-datenlücken-auffüllen).

**Warum:** Kurze Lücken setzten den Schrittzähler zurück und kosteten ein Mehrfaches ihrer Länge. Die Grenze war zuerst 0,9 s und wurde nach dem Versuch mit künstlichen Lücken auf 0,6 s gesenkt. Verworfen: 0,9 s, Erkennungsgrenze anheben, Schritte für lange Lücken schätzen.

**Ergebnis:** Replay des 10,6-km-Laufs (eine Person, 100 Hz, Garmin als Referenz): als Gehen erkannt 38 → 22 s, 13 137 → 13 204 Schritte (Garmin 13 160). Künstliche Lücken: bis 0,5 s deutlich besser, bei 0,6 s etwa neutral, darüber schlechter als ohne Auffüllen. `flutter analyze` ohne Befund, alle 261 Tests bestehen.

**Offen:** Live-Test, Ursache der Lücken, Bluetooth mit höherer Priorität.


## 2026-11-23: Startknopf für Läufe, Halten zum Beenden

**Was:** Die Karte „Running“ öffnet eine Bereitschaftsansicht, der Lauf beginnt erst mit „Start run“. Ein Lauf endet nur durch 3 s Halten (`ActivityHoldButton`), Sessions unverändert. Details in [laufen.md](algorithmen/laufen.md#änderung-23112026-startknopf-und-halten-zum-beenden).

**Warum:** Wunsch des Teams, um versehentliches Starten und Beenden zu verhindern. Verworfen: Halten auch für Sessions, 1,5 s Haltezeit, Schieberegler, Rückfrage für den Lauf.

**Ergebnis:** `flutter analyze` ohne Befund, alle 253 Tests bestehen, Ansicht bei 320 px geprüft.

**Offen:** Test auf dem Gerät beim Laufen, ob 3 s passen.


## 2026-11-23: Laufen stabiler erkennen

**Was:** `RunTracker` behält bei Lücken bis 1,5 s die Schritte im Fenster, beendet Laufen erst unter 40 % statt 60 % Schritten mit Flugphase und nutzt 3,5 statt 3,0 m/s² als Schwelle. Details in [laufen.md](algorithmen/laufen.md#änderung-23112026-laufen-stabiler-erkennen).

**Warum:** Gewählt sind Änderungen, die möglichst wenig von Körper und Laufstil abhängen, weil alle Daten von einer Person stammen. Verworfen: Schwelle 4,0 (vorerst), zwei Maxima, Spanne oder Schrittabstand als zweites Merkmal.

**Ergebnis:** Replay des 10,6-km-Laufs (eine Person, 100 Hz, Garmin als Referenz, durchgehend gelaufen): 547 → 38 s als Gehen erkannt. Die drei Gehaufnahmen vom 18.11. bleiben unverändert. `flutter analyze` ohne Befund, alle 252 Tests bestehen.

**Offen:** Live auf dem Gerät, zügiges Gehen und langsames Joggen mit weiteren Personen. Der Wechsel von Laufen zu Gehen wird etwa 1–2 s später erkannt.


## 2026-11-23: 10,6-km-Lauf draußen, Laufen als Gehen erkannt

**Was:** Lauf vom 22.11. gegen die Garmin-Uhr ausgewertet und jeden als Gehen erkannten Abschnitt einer Ursache zugeordnet. Replay-Tool um `--samples-csv` erweitert, Skript `run_walking_patches.py` für ein Diagramm der ganzen Aufnahme. Der Algorithmus wurde danach geändert, siehe vorheriger Eintrag. Details in [laufen.md](algorithmen/laufen.md#auswertung-23112026-laufen-als-gehen-erkannt).

**Warum:** Die App meldete 11 % des Laufs als Gehen, obwohl durchgehend gelaufen wurde.

**Ergebnis:** Eine Person, OpenEarable 2.0 links, 100 Hz, etwa 80 min, Garmin als Referenz. 84 % der Fehlzeit entstehen, weil das Minimum von |a| im Lauf von 1,7 auf 2,7 m/s² steigt und die Schwelle 3 m/s² zu oft verfehlt, 15 % durch kurze Datenlücken, die das Schrittfenster leeren. Im Replay sinkt die Fehlzeit mit Schwelle 4,0 und behaltenem Fenster von 547 auf 40 s, ohne Gehen als Laufen zu erkennen (42 Gehschritte).

**Offen:** Ob verrutschtes Earable, Kopfhaltung oder Laufstil das Minimum anhebt.


## 2026-11-22: Lauf-Code aufgeräumt

**Was:** Reste des automatischen Starts und Stopps (`RunRecord.automatic`, `secondsSinceRunning`, `trim` mit Sonderfällen) entfernt, `RunBin.runningSteps` in `flightSteps` umbenannt, `stopRun()` gibt den gespeicherten Lauf zurück, CSV-Spalte `automatic` entfernt. Details in [laufen.md](algorithmen/laufen.md#änderung-22112026-aufräumen-des-lauf-codes).

**Warum:** Toter Code seit dem 19.11. und ein doppelt belegter Name. Die Erkennung selbst ist unverändert.

**Ergebnis:** `flutter analyze` ohne Befund, alle 246 Tests bestehen.

## 2026-11-21: Fester Flugzeit-Offset von 40 ms für die Sprunghöhe

**Was:** Neue Sprung-Session (13 Sprünge) Frame für Frame mit 240-fps-Video verglichen. Danach zieht die App von jeder gemessenen Flugzeit 40 ms ab (`ActivityEngine.jumpFlightOffset`). Der Export trägt jetzt `algorithmVersion: heuristic-2`. Details: [algorithmen/sprunghoehe.md](algorithmen/sprunghoehe.md#video-vergleich-session-4-und-fester-offset-21112026).

**Warum:** Die App hat alle 13 Sprünge zu lang gemessen, im Mittel +50 ms (Höhe +4 cm). Der Grund: Am Ohr beginnt der Freifall etwa 40–50 ms, bevor die Zehen den Boden verlassen, und das bei jedem Sprung fast gleich (Streuung 10 ms). Der Offset ist der Median-Fehler über alle 30 Sprünge mit Video (41 ms).

**Verworfen:** Ein Offset, der von der Sprunghöhe abhängt. Kleine Sprünge werden zwar stärker überschätzt, aber dieser Zusammenhang ist nur in einer von drei Sessions deutlich. Beim Prüfen auf jeweils der dritten Session war er schlechter als der feste Offset (MAE 32 bzw. 28 statt 26 ms). Andere Schwellen für Absprung oder Landung brachten weniger.

**Ergebnis:** 1 Person, 30 Sprünge, ca. 100 Hz, Referenz 240-fps-Video. Fit auf je zwei Sessions, Test auf der dritten: MAE der Flugzeit 44 → 26 ms. Mit 40 ms auf allen Daten: Höhe Bias +2,7 → −1,0 cm, MAE 3,9 → 2,2 cm. Replay: jede Flugzeit genau 40 ms kürzer, keine Sprünge verloren. Activity-Tracker-Tests grün, neuer Test sichert ab, dass die Mindestflugzeit für die Rohzeit gilt.

**Offen:** Mit mehreren Personen neu fitten und dort den höhenabhängigen Offset erneut prüfen. Replay von Session 1 (13.11.) liefert keine Sprünge, unabhängig vom Offset. Noch nicht am Gerät nachgetestet.

## 2026-11-21: Aktivitätswahl als eigener Schritt, Sessions löschen

**Was:** „Ready to move?“ (Gerät, Sitz prüfen, Kalibrierung) ist jetzt ein eigener Bildschirm. Erst „Continue“ öffnet die Aktivitätswahl mit den vier Kacheln und der letzten Session. Nach „End session“ landet man wieder bei der Aktivitätswahl. In der Session-Liste hat jede beendete Session einen Löschen-Button mit Rückfrage. Gelöscht werden der Eintrag, die Roh-CSV und eventuelle Exporte, und die Schritte der Session fallen aus dem Tageswert.

**Warum:** Am Tablet standen Check und Aktivitätswahl auf einer langen Seite. Die Kacheln lagen unter der Falz und wirkten wie ein Teil der Vorbereitung. Getrennt ist die Reihenfolge eindeutig: erst bereit machen, dann wählen. Löschen braucht man, weil beim Testen viele kurze Probe-Sessions entstehen, die die Liste und spätere Auswertungen verstopfen.

**Verworfen:** Wischen zum Löschen. Auf dem Tablet schwer zu entdecken und leicht aus Versehen auszulösen. Die laufende Session lässt sich nicht löschen, sie muss erst beendet werden.

**Ergebnis:** Controller-Test fürs Löschen (Eintrag, Dateien, Tageswert, laufende Session geschützt) und Widget-Tests für den neuen Ablauf. `flutter analyze` ohne Befund, alle 221 Tests grün.

## 2026-11-20: Weitere Auswertungen des Laufs

**Was:** Zusammenfassung um Schrittlänge, Kilometer-Splits, Gehpausen, erste gegen zweite Hälfte, Gleichmäßigkeit der Kadenz, Bodenkontakt- und Flugzeit und den Vergleich mit früheren Läufen erweitert. Details in [laufen.md](algorithmen/laufen.md#änderung-20112026-weitere-auswertungen-des-laufs).

**Warum:** Wunsch des Teams. Bodenkontakt und Flugzeit gewählt, weil der Garmin-Laufsensor dafür eine Referenz liefert. Nicht gewählt: vertikale Kopfbewegung und Höhenmeter (Barometer).

**Ergebnis:** 6-km-Lauf vom 19.11., eine Person, 100 Hz, Garmin als Referenz: Bodenkontakt 206 ms (Garmin 206 ms, Schwelle darauf angepasst, keine Validierung), Flugzeit 150 ms (Garmin etwa 154 ms). Dabei gefunden: Die Laufkadenz fiel scheinbar um 6 %, weil später im Lauf weniger Schritte eine Flugphase zeigten. Laufschritte sind jetzt alle Schritte in Laufzeit; Laufkadenz 168,6/min (Garmin 168). `flutter analyze` ohne Befund, alle 246 Tests bestehen, Ansicht bei 320 px geprüft, APK gebaut.

**Offen:** Bodenkontakt und Flugzeit an weiteren Personen und Läufen prüfen; Live-Test auf dem Gerät.

## 2026-11-20: Laufen aufzeichnen ohne Live-Entscheidung, Aufteilung Laufen/Gehen

**Was:** Live-Ansicht zeigt nur noch „Recording“ und Werte seit dem Start, kein „Waiting for running steps“ oder „Not running“. Gekürzt wird erst beim Stopp, die abgeschnittene Zeit wird gespeichert und angezeigt. Zusammenfassung mit Gesamt- und Laufpace und einer Tabelle Laufen/Gehen (Zeitanteil, Zeit, Schritte, Schrittanteil, Distanz, Kadenz, Pace). Eine Aufnahme ohne Laufen wird ganz gespeichert statt verworfen. Details in [laufen.md](algorithmen/laufen.md#änderung-20112026-aufnahme-ohne-live-entscheidung-aufteilung-laufengehen).

**Warum:** Wunsch des Teams nach dem 6-km-Lauf, bei dem die Live-Anzeige wie eine Pause wirkte. Verworfen: Gehaufnahmen verwerfen, schon live kürzen.

**Ergebnis:** Dabei gefunden: Ein reiner Gehabschnitt am Ende blieb wegen der Verzögerung des Klassifikators im Lauf. Ein Abschnitt zählt jetzt nur mit Laufzeit und Laufschritt als Laufen. `flutter analyze` ohne Befund, alle 241 Tests bestehen, Ansicht bei 320 px geprüft.

**Offen:** Live auf dem Gerät noch nicht getestet.

## 2026-11-19: Herzfrequenz aus dem Activity Tracker entfernt

**Was:** PPG-Stream, `PpgFilter`, Anzeige, Statistik und Export der Herzfrequenz im Activity Tracker entfernt. Heart-Tracker-App unverändert. Details in [laufen.md](algorithmen/laufen.md#änderung-19112026-herzfrequenz-entfernt).

**Warum:** Beim Laufen kein brauchbarer Wert (Vergleich mit Brustgurt, siehe nächster Eintrag), falsche „good“-Werte sind schlimmer als keine. Verworfen: nur ausblenden und weiter aufzeichnen.

**Ergebnis:** `flutter analyze` ohne Befund, alle 241 Tests bestehen. Ältere Sessions mit Herzfrequenz werden weiter gelesen.

**Offen:** Ob ohne PPG-Stream weniger Datenlücken auftreten; Herzfrequenz-Alternativen (Brustgurt per Bluetooth, Mikrofon) erst nach Messung in Ruhe.

## 2026-11-19: Herzfrequenz beim Laufen gegen Brustgurt

**Was:** Herzfrequenz des OpenEarable beim 6-km-Lauf mit dem Brustgurt der Garmin-Uhr verglichen, live und aus dem Roh-PPG. Details in [laufen.md](algorithmen/laufen.md#auswertung-19112026-herzfrequenz-gegen-brustgurt).

**Warum:** Die App zeigt beim Laufen Herzfrequenz an; bisher ohne jede Referenz.

**Ergebnis:** Eine Person, PPG 50 Hz, etwa 39 min, Brustgurt meist 165–180 bpm. Live: 99,6 % der Schätzungen verworfen, die 10 akzeptierten lagen bei 51–56 bpm (Fehler etwa −120 bpm), alle während kurzer Stopps. Im Roh-PPG dominiert die Schrittbewegung (Doppelschritt- oder Schrittfrequenz in über 95 % der Fenster), der Puls liegt nur 5–10 bpm über der Kadenz. Eine einfache Bewegungskompensation mit der IMU brachte keine Verbesserung (0–1 % Treffer innerhalb 5 bpm).

Replay durch den unveränderten `PpgFilter` mit den Einstellungen der Heart-Tracker-App (Beschleunigung 50 Hz) ergibt dasselbe; ohne Bewegungsdaten meldet der Filter „good“, misst aber den Doppelschritt (Median 85 bpm).

**Offen:** Messung in Ruhe und beim Gehen mit Brustgurt; beide Ohrstöpsel (bisher nur links aufgenommen); Sitz des Earables; ob die App beim Laufen die Herzfrequenz überhaupt anzeigen soll.

## 2026-11-19: 6-km-Lauf draußen, Schrittzähler setzte beim Laufen aus

**Was:** Erster Lauf draußen mit Garmin-Uhr als Referenz ausgewertet. Zwei Fehler im Schrittzähler behoben: Nach einer Datenlücke über 0,12 s wartete die Engine auf 1,5 s Stillstand, und jedes bei ±2 g abgeschnittene Sample setzte den Schrittzähler zurück. Außerdem auf Wunsch des Teams den automatischen Start und Stopp eines Laufs entfernt, Läufe werden nur noch manuell gestartet und beendet. Details in [schrittzaehler.md](algorithmen/schrittzaehler.md#änderung-19112026-kein-stillstand-nach-datenlücken-übersteuerung-beim-laufen) und [laufen.md](algorithmen/laufen.md#änderung-19112026-nur-noch-manueller-start-und-stopp).

**Warum:** Der Lauf wirkte in der App auf den ersten 1,5 km pausiert und pausierte danach mehrmals. Die Sensordaten waren fast lückenlos, aber die App zählte in 14 von 39 Minuten keinen Schritt. Ursache war eine einzelne Lücke von 0,21 s nach 13 s, danach wartete die Engine auf Stillstand. Alle drei Stopps während des Laufs (Garmin dafür jeweils pausiert) entstanden, weil die App zum Kalibrieren Stillstand verlangte. Der Auto-Start und -Stopp war nicht die Ursache, wird aber trotzdem entfernt, weil ein scheinbar zufällig startender oder endender Lauf schwer nachvollziehbar ist. Verworfen: Lückengrenze anheben, bei langen Lücken doch neu kalibrieren, Auto-Zeiten nur verlängern.

**Ergebnis:** Eine Person, OpenEarable 2.0 links, 100 Hz, 6 km in etwa 39 min, Referenz Garmin (6504 Schritte, 6012 m). Live: 2541 Schritte im Lauf, 1357 s Laufzeit. Replay mit Änderungen: 6486 Schritte (−0,3 %), 2256 s als Laufen erkannt, Distanz 6361 m (+5,8 %, ohne Kalibrierung der Schrittlänge). Ältere Aufnahmen zählen unverändert. Alle 242 Tests bestehen.

**Offen:**

- Live-Test mit der neuen Version steht aus.
- Nur eine Person und ein Lauf. Weitere Läufe mit anderen Personen und Tempi.
- Ob abgeschnittene Samples beim Gehen (Stampfen) jetzt Fehlzählungen erzeugen, ist ungetestet.

## 2026-11-19: Laufen wurde live nie erkannt, doppelte Zeitstempel

**Was:** `RunTracker` überspringt Samples, deren Sensorzeit nicht vorrückt, statt sie als Lücke zu behandeln. Details in [algorithmen/laufen.md](algorithmen/laufen.md#änderung-19112026-doppelte-zeitstempel).

**Warum:** Beim Test in der App zählten die Schritte, die Laufzeit blieb aber bei 0:00. Eine Recorder-Aufnahme eines Indoor-Laufs zeigt klare Flugphasen (31 von 36 Schritten unter 3 m/s²), im Replay wird Laufen erkannt. Die Schwelle war also nicht die Ursache. Der Schrittzähler überspringt doppelte Zeitstempel, der `RunTracker` verwarf bei jedem davon seine Schritte. Verworfen: Schwelle anheben, Formmerkmale der Flugphase (beides ohne Bedarf in den Daten).

**Ergebnis:** Eine Person, drinnen auf Socken, OpenEarable 2.0 links, Recorder mit 50 Hz, 20 s, 19.11.2026, ohne Referenz. Neuer Test mit Duplikaten alle 0,3 s schlägt ohne die Änderung fehl, mit ihr nicht. Alle 100 Activity-Tracker-Tests bestehen.

**Offen:**

- Ursache noch nicht am Export der Activity-Tracker-Session bestätigt, nur aus Symptom und Code abgeleitet. Nächster Live-Test zeigt es.
- Beim Wenden im Raum fällt die Schrittkette alle etwa 3,5 s kurz ab.

## 2026-11-19: Laufen als Übung, automatisch erkannt

**Was:** Neue Laufen-Funktion im Activity Tracker, Details in [algorithmen/laufen.md](algorithmen/laufen.md). Manuell startbar, startet nach 2 Minuten Laufen automatisch (rückdatiert) und endet nach 4 Minuten ohne Laufen. Gehen am Anfang und Ende wird abgeschnitten, Gehen dazwischen zählt mit. Erfasst werden Laufzeit, Distanz, Pace, Kadenz und Herzfrequenz, als Mittelwerte und Verläufe in der Zusammenfassung. Die Distanz lässt sich korrigieren und kalibriert die Schrittlänge für spätere Läufe. Export: Zeitachse der Läufe, Herzfrequenz und Roh-PPG als CSV. Alle Schritte zählen weiter im Schrittzähler. Der Bildschirm bleibt während einer Session an. Dabei gefunden und behoben: Nach dem Laufen wurden keine Gehschritte mehr gezählt ([Schrittzähler](algorithmen/schrittzaehler.md#änderung-19112026-schwelle-sinkt-nach-dem-laufen-wieder)).

**Warum:** Laufen wird an der Flugphase erkannt: Pro Laufschritt fällt die gesamte Beschleunigung unter 3 m/s², beim Gehen nie. Die Distanz kommt aus Schritten × Schrittlänge, weil das Earable keine Position kennt. Verworfen: GPS des Handys (Berechtigung, neue Abhängigkeit, geht nicht drinnen oder auf dem Laufband) und ein Hintergrunddienst (viel nativer Code). Die Herzfrequenz nutzt den vorhandenen Filter der Heart-Tracker-App, aber mit der 100-Hz-Beschleunigung als Bewegungsreferenz, weil 50 Hz die Sprunghöhe unbrauchbar machen würden.

**Ergebnis:** Eine Aufnahme mit Laufen, eine Person, OpenEarable 2.0 links, 100 Hz, 18.11.2026, ohne Referenz. 96 % von 89 Laufschritten hatten eine Flugphase, keiner von 46 Gehschritten. Laufen erkannt etwa 1 s nach Beginn und 1,5 s nach dem letzten Laufschritt beendet. 18 neue Tests (Tracker, Controller, Oberfläche bei 320 und 390 px, PPG-Konfiguration), alle 240 Tests bestehen.

**Offen:**

- Distanz, Pace und Herzfrequenz sind ungeprüft. Nötig sind Läufe auf bekannter Strecke mit Brustgurt, mehrere Personen und Tempi.
- Herzfrequenz beim Laufen: Der Filter verwirft Fenster mit starker Bewegung, und die Kadenz liegt im Pulsbereich. Mit Lücken und Artefakten ist zu rechnen.
- Die Schwelle 3 m/s² stammt aus einer Aufnahme einer Person.

## 2026-11-19: Hinsetzen nach dem Gehen zählt nicht mehr als Schritt

**Was:** Der Schrittzähler prüft die Form jedes Peaks. Lag das Signal davor länger als eine Kadenz unter seiner langsamen Grundlinie (ohne bekannte Kadenz: 0,75 s), wird der Peak ignoriert. Details in [algorithmen/schrittzaehler.md](algorithmen/schrittzaehler.md#änderung-19112026-hinsetzen-nach-dem-gehen).

**Warum:** Beim Testen zählte Hinsetzen nach dem Gehen als 2 Schritte. Das Hinsetzen erzeugt einen schrittähnlichen Peak, und das Überbrücken vom 08.11. zählte ihn als 2 Schritte, weil er etwa beim 2-Fachen der Kadenz kam. Die Absenkphase davor dauert beim Hinsetzen aber etwa doppelt so lang wie bei einem Schritt. Verworfen: Überbrückung erst nach dem nächsten Schritt zählen (verwirft echte Schritte, wenn man danach stehen bleibt), Höhenänderung durch doppelte Integration (Drift so groß wie der Effekt), Kopfneigung (trennt nicht).

**Ergebnis:** 3 Aufnahmen einer Person, OpenEarable 2.0 links, 100 Hz, 18.11.2026, ohne Referenzmessung. Echte Schritte: Mulde höchstens 0,40 s bzw. 0,70 Kadenzen (135 Ereignisse), Hinsetzen: 0,82 s bzw. 1,39 Kadenzen (1 Ereignis). Replay vorher → nachher: Gehen und Hinsetzen 11 → 9 (die 2 beim Hinsetzen fallen weg), Hinsetzen/Aufstehen und Gehen 11 → 10, Gehen und Laufen 135 → 135. 3 neue synthetische Tests, alle 80 Activity-Tracker-Tests und 222 Tests insgesamt bestehen. Rohdaten bleiben lokal.

**Offen:**

- Nur ein Beispiel für Hinsetzen nach dem Gehen. Mehr Aufnahmen mit gezählten Schritten, mehreren Personen, Stühlen und Tempi.
- Der eine Schritt weniger bei Hinsetzen/Aufstehen kommt vom Start der Gehphase (3 regelmäßige Peaks), nicht von einem abgelehnten Schritt. Ob 10 oder 11 stimmt, ist ohne Referenz offen.
- Barometer als zweites Signal für Hinsetzen und Aufstehen prüfen. In den Aufnahmen war es nicht aktiv.
- Das Skript für Replay und Abbildungen liegt noch nicht im Repo.

## 2026-11-17: Eine Session pro Aktivität

**Was:** Der Tracker legt Sessions nur noch an, wenn man eine Aktivität antippt. Die Übersicht hat vier Kacheln: Steps, Squats, Push-ups, Jump test. Jede startet ihre eigene Session. „End session“ oder Zurück (mit Rückfrage) beendet sie und führt zurück zur Übersicht. Die Übersicht zählt und speichert nichts. Wer den Tracker verlässt, beendet eine noch laufende Session und gibt das Earable frei. Die Session-Liste zeigt pro Eintrag die Aktivität und das passende Ergebnis.

**Warum:** Am Gerätetest vom 17.11. lagen nach kurzer Zeit mehrere nie beendete Sessions in der Liste. Ursache war der Ablauf vom 13.11.: „Start tracking“ öffnete eine app-weite Schritt-Session, und jedes Ende eines Sprung-Tests startete sofort die nächste. So lief praktisch immer eine Session im Hintergrund, auch ohne dass jemand etwas messen wollte. Die Entscheidung vom 13.11. („Session läuft app-weit weiter“) ist damit ersetzt.

**Verworfen:** Tagesschritte auf der Übersicht ohne Session weiterzählen. Dann gäbe es Schritte ohne Roh-CSV, und die Schritt-Auswertung bräuchte doch wieder einen eigenen Modus. Schritte sind jetzt eine Aktivität wie die anderen. „Today“ zählt nur Schritte aus Schritt-Sessions.

**Nebenbei:** Sprünge landen nur noch in Sprung-Sessions. Vorher konnte die Schritt-Session nach einer Ruhephase auch Sprünge speichern.

**Ergebnis:** Controller- und Widget-Tests für den neuen Ablauf (Übersicht legt keine Session an, Zurück beendet genau die eine Session, Verlassen schließt alles). `flutter analyze` ohne Befund, Activity-Tracker-Tests grün. Ältere gespeicherte Sessions haben keine Aktivität und erscheinen als „Workout“.

Sprungdaten desselben Tests: [algorithmen/sprunghoehe.md](algorithmen/sprunghoehe.md#gerätetest-ohne-referenz-17112026).

## 2026-11-15: Sprunghöhe gegen 240-fps-Video geprüft und Absprung korrigiert

**Was:** Zwei Sprung-Sessions vom 13.11. (1 Person, 17 Sprünge) Frame für Frame mit Slow-Motion-Video verglichen. Danach den Absprung im Detektor umgebaut. Details in [algorithmen/sprunghoehe.md](algorithmen/sprunghoehe.md#erster-vergleich-mit-slow-motion-video-13112026).

**Warum:** Die App lag im Mittel 51 ms bei der Flugzeit (5 cm bei der Höhe) zu niedrig, einzelne Sprünge bis 180 ms. Die Roh-CSVs zeigen die Ursache: Nach dem Abdruck pendelt |a| bis 0,2 s um die Freifall-Schwelle. Der Fix vom 13.11. hat den Absprung deshalb zu spät gesetzt. Jetzt zählt die erste Unterschreitung nach dem letzten Abdruck-Sample, und nur ein Aufprall beendet den Flug.

**Ergebnis:** Replay derselben Daten: MAE der Flugzeit 75 → 40 ms, Bias −51 → +20 ms, 17 statt 16 Sprünge mit Höhe. `flightOffset` bewusst nicht gefittet (nur 1 Person). 220 Tests grün, `flutter analyze` ohne Befund. Noch nicht am Gerät nachgetestet. Videos, Roh-CSVs und die Excel-Auswertung bleiben lokal.

## 2026-11-13: Sprung-Test am Earable und Session-Navigation

**Was:** `feat/jump-height` auf den aktuellen `main` rebased. Erster Sprung-Test mit Hardware (1 Person, 4 Sprünge, ca. 100 Hz, keine Referenz): Die App zeigte keine einzige Höhe. Ursachen und Fix in [algorithmen/sprunghoehe.md](algorithmen/sprunghoehe.md#erster-hardware-test-13112026). Replay der Aufnahme: 3 von 3 gültigen Sprüngen erkannt.

Außerdem drei Navigationsfehler behoben:

- Zurück aus dem Sprung-Test ließ den Modus auf „Jumps“, danach war keine Übung mehr wählbar. Der Sprung-Test hat unten nur noch „Pause“ und „End session“, Zurück fragt dasselbe. „End session“ speichert die Session und startet sofort eine neue auf demselben, schon kalibrierten Earable. Man landet direkt auf der Schritt-Übersicht. „End and save session“ in der Session-Ansicht macht dasselbe. Das komplette Tracking beendet man über die Übersicht (Menü oder Zurück-Dialog). Entscheidung nach zwei Gerätetests: Für Sprungmessungen soll eine Session ein Testblock sein, der sich ohne Neuverbinden abschließen lässt.
- Session beenden trennte das Earable, man musste neu verbinden. Jetzt bleibt es verbunden und kalibriert, die nächste Session startet direkt. Freigegeben wird es erst beim Verlassen des Trackers.
- „Back to tracking“ in der Zusammenfassung ging nur zur Session-Liste zurück. Jetzt springt es bis zum Tracker.

**Warum so:** Die Session selbst läuft bewusst app-weit weiter, damit Schritte zwischen Screens nicht verloren gehen. Deshalb kein automatisches Beenden beim Zurück, sondern eine Frage.

**Ergebnis:** Synthetischer Regressionstest für die reale Signalform, Widget-Test für den ganzen Zurück- und Beenden-Ablauf. 219 Tests grün, `flutter analyze` ohne Befund. Noch nicht am Gerät nachgetestet.


## 2026-11-10: Push-up-Erkennung leicht empfindlicher eingestellt

Absenkschwelle 0,020 → 0,019 m/s und Rückkehrbeginn 0,015 → 0,013 m/s.
Mindesthub, Rückwegprüfung und Mindestdauer bleiben bestehen. Auf Wunsch
nur die vorhandenen Push-up-Tests und den lokalen Replay erneut geprüft.
Rohdaten unter `data/` bleiben außerhalb des Commits.

## 2026-11-10: Lowering-Blockade anhand einer lokalen Aufnahme geprüft

**Befund:** Die lokale Aufnahme hat etwa 100 Hz und keine Zeitlücken über 120 ms.
Mit dem bisherigen Code werden 3 Wiederholungen gezählt; die qualitative
Selbstauskunft liegt bei ungefähr 5–7, eine Videoannotation fehlt.

**Änderung:** Gedämpfte Integratoren begrenzen Offsetdrift. Ein separater,
ungedämpfter Rückweg-Proxy schützt Teilbewegungen nach Pausen. Für kontinuierliche
Zyklen wird zusätzlich die Dauer und Stärke beider Bewegungsphasen verglichen.

**Ergebnis:** Replay zählt 6 Wiederholungen. Alle 49 Push-up-Tests und 216 Tests
insgesamt bestehen, einschließlich Teilrückkehr und neuer Offsetwechsel-Fälle.
Das ist ein Entwicklungsvergleich an einer einzelnen, nicht exakt annotierten
Aufnahme; keine unabhängige Genauigkeitsevaluation. Rohdaten bleiben lokal.

## 2026-11-10: Kontinuierliche Push-ups nach Praxisrückmeldung

**Was:** Lokale Bewegungsabbrüche behalten jetzt die Satzkalibrierung. Kein neuer
Startpositions-Halt nach verworfenen Zyklen, Kopfrotationen oder Clipping.
Kleinere Bewegungen werden sensitiver erkannt; Umkehrpunkt und Driftkorrektur
berücksichtigen langsame Bewegungen. Englische UI erklärt den einmaligen Halt.

**Warum:** Der vollständige Reset blockierte nach einer unsicheren Wiederholung
erneut für die Startposition. Nur die Stillhaltezeit zu verkürzen hätte die
Ursache nicht beseitigt. Echte Datenlücken und Pausen verlangen weiter eine
neue Kalibrierung. Parameter und Gegenproben im
[Algorithmusbericht](algorithmen/liegestuetze.md#anpassung-nach-erstem-praxistest-am-10112026).

**Evaluation:** Synthetische Regressionen für nahtlose kleinere Zyklen, Störungen,
Teilbewegungen und ungleiches Tempo. Keine neuen Probandenaufnahmen oder
quantitativen Hardware-Messungen; die Praxisrückmeldung ist qualitativ.
46 Push-up-Tests und 213 Tests insgesamt bestanden, `flutter analyze` ohne Befund.

**Offen:** Erneuter Test am Earable, danach anhand synchronisierter Referenzen
prüfen, ob die höhere Sensitivität zusätzliche Fehlzählungen erzeugt.

## 2026-11-10: Push-up-Zähler nach Rebase geprüft und korrigiert

**Was:** `feat/activity-tracker` auf `origin/main` rebased; neuere Android-Toolchain
bei einem Konflikt beibehalten. Weiterentwicklung auf `fix/pushup-tracker-review`.
Eigener Push-up-Detektor mit Startpositions-Offsetkorrektur, erhaltener Absenkung
bei Pausen und Abbruch bei starken Kopfrotationen. Squat-Algorithmus unverändert.

**Warum:** Die bisherige Integrationsdämpfung konnte eine kleine Rückbewegung nach
einer Pause als vollständige Wiederholung zählen. Stattdessen wird der Weg über
den kurzen Zyklus erhalten; Restgeschwindigkeit wird zwischen Zyklen nicht
künstlich zurückgesetzt. Details und verworfene Alternativen unter
[Liegestütz-Algorithmus](algorithmen/liegestuetze.md).

**Ergebnis:** 38 gezielte Regressionstests. In 15 idealen Signalen mit je 6 Zyklen,
100 Hz, 8/16/25 cm simuliertem Hub und 1–7 s Zyklusdauer: zuvor 82/90, jetzt 90/90
gezählte Wiederholungen. Eine Teilrückkehr von 2 cm nach 16 cm Absenken und 3 s
Pause zählt jetzt 0 statt 1. Personenzahl: 0, keine realen Messdaten.
`flutter analyze` ohne Befund; vollständige Testsuite: 205 bestanden;
Formatierungsprüfung der geänderten Dart-Dateien ohne Änderungen.

**Offen:** Hardware-/Nutzerevaluation, belastbare Parameter und Abgrenzung von
Kopfbewegungen gegenüber echten Körperzyklen. Kein Nachweis von Ausführungsqualität.

## 2026-11-08: Schrittzähler robuster gemacht

**Was:** Fünf Änderungen am `_StepDetector` in `activity_engine.dart`:

1. **Kopfschütteln:** Die Drehrate wird in Gieren (um die Schwerkraftachse) und Kippen zerlegt. Nur Kippen über 1,6 rad/s unterdrückt Peaks.
2. **Band-Pass:** Zusätzlicher Hochpass bei 0,5 Hz vor der Peak-Erkennung, zusammen mit dem bestehenden Tiefpass ein Band von 0,5–2,9 Hz. Gilt nur für den Schrittzähler.
3. **Median-Kadenz:** Die Regelmäßigkeit wird gegen den Median der letzten 4 Schrittabstände geprüft statt nur gegen den vorigen.
4. **Lücken überbrücken:** In einer bestätigten Gehphase zählt ein Abstand von etwa 2× oder 3× der Kadenz (±25 %) die fehlenden Schritte mit, statt die Gehphase abzubrechen.
5. **Ein Ausreißer erlaubt:** Ein einzelner unregelmäßiger Peak in einer bestätigten Gehphase wird ignoriert. Erst ein zweiter in Folge beendet sie.

**Warum:** Bei Tests mit der Hardware fielen Schritte weg, solange der Kopf beim Gehen geschüttelt wurde. Die Gyro-Schwelle galt für den Betrag der Drehrate, Kopfschütteln erreicht etwa 5 rad/s, verändert die vertikale Beschleunigung aber nicht. Jeder unterdrückte Peak verdoppelte außerdem den nächsten Schrittabstand, die Gehphase brach ab und es brauchte 3 neue Peaks. Punkte 2–5 sollen mehr echte Schritte durchlassen, ohne die Schwellen zu senken: Überbrücken und Ausreißer gelten nur in bereits bestätigten Gehphasen, der Start einer Gehphase bleibt so streng wie vorher. Der Hochpass liegt bei 0,5 statt 0,7 Hz, damit sehr langsames Gehen (ca. 0,8 Schritte/s) nicht zu stark gedämpft wird.

**Verworfen:** Die Gyro-Schwelle einfach anheben, weil dann auch schnelles Nicken durchkäme, das die vertikale Beschleunigung tatsächlich verfälscht.

**Ergebnis:** Nur synthetische Tests mit 100 Hz. Gehen mit 2 Hz und gleichzeitigem Kopfschütteln (Gieren, Spitze 4,9 rad/s): 20 von 20 Schritten. Kopfschütteln im Stehen: 0 Schritte. Auf dem aktuellen `main` (Stand 2026-11-18) bestehen alle 77 Activity-Tracker-Tests und 219 Tests insgesamt. Für Punkte 2–5 gibt es noch keine eigenen Tests. Keine Messung mit Personen.

**Offen:**

- Mit echten Aufnahmen vorher/nachher vergleichen, besonders die Negativbeispiele (Kopfschütteln und Nicken im Stehen, Hinsetzen, Aufstehen).
- Eigene Tests für Band-Pass, Überbrücken und Ausreißer.
- Kopf zur Schulter neigen (Rollen) unterdrückt weiterhin Schritte.
- Einzelne langsame Schritte werden weiterhin nicht gezählt.
- [algorithmen/schrittzaehler.md](algorithmen/schrittzaehler.md) beschreibt erst Änderung 1.

## 2026-11-07: Sprunghöhe überarbeitet

**Was:** Phils Sprungdetektor aus `feat/activity-tracker` übernommen und an zwei Stellen korrigiert. Details in [algorithmen/sprunghoehe.md](algorithmen/sprunghoehe.md).

**Warum:** Der Prototyp verwarf jeden Sprung, sobald der Sensor bei ±2 g abschnitt. Beim Landen am Kopf passiert das fast immer, die App hätte also kaum je eine Höhe angezeigt. Für die Flugzeit-Methode zählen aber nur die Zeitpunkte, an denen die Beschleunigung die Freifall-Schwelle kreuzt, und die liegen weit unter 2 g. Außerdem werden diese Zeitpunkte jetzt zwischen zwei Samples interpoliert, weil 10 ms Fehler bei 100 Hz bis zu ca. 1,2 cm Höhe ausmachen. Verworfen: Höhe über die Abhebegeschwindigkeit (Abdruck wird ebenfalls abgeschnitten) und doppelte Integration (Drift).

**Ergebnis:** Nur synthetische Tests. Flugzeit mit Interpolation innerhalb 1 ms, ohne 7 ms daneben. Keine Messung mit Hardware oder Personen.

**Offen:**

- Evaluation mit Slow-Motion-Video als Referenz, Plan steht im Algorithmus-Dokument.
- `flightOffset` gegen die Referenz fitten.
- Messbereich der OE2-IMU prüfen.


## 2026-11-06: Android-Build auf Java 25 umgestellt

**Was:** Gradle von 8.14 auf 9.3.1 aktualisiert, AGP von 8.12.1 auf 9.1.0, Kotlin von 2.2.21 auf 2.4.0.

**Warum:** Der Build brach unter Java 25 ab, weil Gradle das erst ab Version 9.1 unterstützt. Wir nehmen 9.3.1 statt einer neueren Version, weil das die höchste ist, die Flutter 3.47 kennt. AGP und Kotlin entsprechen der Vorlage von Flutter 3.47. Die Alternative, lokal ein älteres JDK zu installieren und per `flutter config --jdk-dir` einzustellen, hätte jeder im Team einzeln machen müssen.

**Folgeänderungen, die dafür nötig waren:**

- `flutter_headset_detector` entfernt. Es nutzt `jcenter()`, das in Gradle 9 nicht mehr existiert, und es gibt keine neuere Version. Die App verwendete das Paket nirgends.
- `android.newDsl` und `android.builtInKotlin` auf `false` gesetzt, wie in der Flutter-Vorlage. Mit AGP 9 gehen sonst Flutter-Plugins kaputt.
- `proguard-android.txt` durch `proguard-android-optimize.txt` ersetzt, weil AGP 9 die alte Datei ablehnt. Mit `-dontoptimize` in `proguard-rules.pro` bleibt das Verhalten der Release-App wie bisher.

**Ergebnis:** Mit Java 25.0.3 und Flutter 3.47.6 laufen Debug- und Release-APK durch, `flutter analyze` ist sauber und alle 142 Tests bestehen.

**Offen:**

- Noch nicht auf einem echten Gerät ausprobiert.
- `ios/Podfile.lock` wurde von Hand angepasst, weil unter Windows kein `pod install` läuft.
- `-dontoptimize` kann raus, sobald ein Release-Build mit R8-Optimierung auf einem Gerät getestet wurde.
- Flutter warnt, dass künftige Versionen Plugins mit eigenem Kotlin-Plugin nicht mehr bauen (`flutter_archive`, `mcumgr_flutter`). Das betrifft uns erst beim nächsten Flutter-Update.
