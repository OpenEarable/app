# Journal

Neueste Einträge oben. Format siehe [README](README.md#journal-eintrag).

## 2026-12-11: Absprung-Höhe auf dieselbe 40-ms-Regel wie die Flugzeit umgestellt

**Was:** Die Absprunggeschwindigkeit wird jetzt bis zur Freifall-Unterschreitung integriert. Danach wird wie bei der Flugzeit-Methode der 40-ms-Offset abgezogen: `v − g · 0,02`. Vorher lief die Integration 40 ms weiter. Das zog `g · 0,04` ab, und die Absprung-Höhe lag dadurch für denselben Sprung rund 4 cm zu tief. Details: [algorithmen/sprunghoehe.md](algorithmen/sprunghoehe.md#erste-session-mit-8-g-09122026).

**Warum:** Aufgefallen in der ersten Session mit ±8 g (09.12., 1 Person, OpenEarable-CBE6, 7 Sprünge, keine Referenz). Bei Sprung 6 passt die Geschwindigkeit an der Freifall-Unterschreitung (2,20 m/s) gut zur rohen Flugzeit (0,434 s, also 2,13 m/s). Die alte Formel machte daraus trotzdem 15,3 statt 19,0 cm. Export jetzt `algorithmVersion: heuristic-4`. Der synthetische Test war auf die alte Formel abgestimmt und ist jetzt physikalisch konsistent gebaut.

**Ergebnis:** Replay der Session: Sprung 6 jetzt 20,5 statt 15,3 cm (Flugzeit 19,0 cm). Sprung 2 und 7 bleiben markiert (1,8 bzw. 5,0 cm gegenüber 13,4 bzw. 10,9 cm). Die Messbereichsumstellung ist für CBE6 bestätigt: Spitzen bis 4,3 g, nichts abgeschnitten.

**Offen:** Nach dem Abdruck bleibt der Kopf oft noch 0,1–0,3 s bei 0,3–0,5 g, bevor die Freifall-Schwelle erreicht wird. Dabei geht in der Integration Geschwindigkeit verloren. Das erst mit Video-Referenz angehen. Nur vor 3 von 7 Sprüngen gab es eine Ruhephase.

## 2026-12-01: IMU auf ±8 g, Absprunggeschwindigkeit als Gegenprobe zur Sprunghöhe

**Was:** Der Lehrstuhl hat die Firmware unserer Earables von ±2 g auf ±8 g umgestellt. Die App schätzt jetzt zusätzlich zur Flugzeit die Absprunggeschwindigkeit: Sie integriert die vertikale Beschleunigung von der letzten Ruhephase bis zum Abheben der Zehen und rechnet `h = v²/2g`. Weichen beide Höhen mehr als 5 cm bzw. 30 % voneinander ab, markiert die App den Sprung („legs tucked?“ bzw. „early landing?“). Export: `algorithmVersion: heuristic-3` mit `takeoffSpeed`, `takeoffHeightCm` und `consistent` pro Sprung. Details: [algorithmen/sprunghoehe.md](algorithmen/sprunghoehe.md#gegenprobe-über-die-absprunggeschwindigkeit-01122026).

**Warum:** Wer die Beine anzieht oder mit gebeugten Knien landet, verlängert die Flugzeit, ohne höher zu springen (bis 15 cm Fehler am 13.11.). Die Absprunggeschwindigkeit hängt davon nicht ab. Mit ±2 g war der Abdruck aber fast immer abgeschnitten, deshalb erst jetzt.

**Verworfen:** Die Absprung-Höhe gleich als Hauptwert anzeigen. Ohne Video-Vergleich mit ±8 g ist ihre Genauigkeit unbekannt, die Flugzeit-Höhe ist geprüft (MAE 2,2 cm). Den Scheitelpunkt aus den IMU-Daten ablesen und die Steigzeit verdoppeln: Im Flug misst der Sensor durchgehend etwa 0 g, der Scheitelpunkt ist im Signal nicht zu sehen.

**Ergebnis:** Synthetische Tests grün (Geschwindigkeit auf 0,08 m/s genau, Markierung bei längerer Flugzeit, keine Schätzung bei abgeschnittenem Abdruck oder ohne Ruhephase). Replay alter ±2-g-Aufnahmen (1 Person): Ruhephase vor 10 von 15 Sprüngen mit Pause, aber nur vor 5 von 13 in einer schnellen Sprungfolge. Für die Genauigkeit gibt es noch keine Aussage.

**App-Seite:** `open_earable_flutter` 2.5.0 dekodiert das kompakte IMU-Format fest mit ±2 g. Das Paket liegt deshalb gepatcht unter `open_wearable/third_party/` und ist per `dependency_overrides` eingebunden. Verworfen: ein Fork auf GitHub (zusätzliches öffentliches Repo) und ein Faktor 4 nur im Activity Tracker (Sensoransicht und Recorder wären falsch geblieben). Folge: Earables mit Standard-Firmware zeigen in unserer App viermal zu große Werte.

**Offen:** Am Gerät mit ±8 g nachtesten (in Ruhe ca. 9,8 m/s²). Danach erste Video-Session mit ±8 g, Toleranz festlegen, ein paar Sprünge absichtlich mit angezogenen Beinen.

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
