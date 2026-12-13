# Sprunghöhe

Stand: 01.12.2026. Code: [`activity_engine.dart`](../../open_wearable/lib/apps/activity_tracker/models/activity_engine.dart), Klasse `_JumpDetector`. Grundlage ist Phils Prototyp vom 06.11.2026.

## Ansatz: Flugzeit

Während der Flugphase ist der Kopf im freien Fall, der Beschleunigungssensor misst dann fast 0 g. Aus der Flugzeit `t` folgt die Höhe des Körperschwerpunkts:

```text
h = g · t² / 8
```

Das ist dieselbe Methode, die Kontaktmatten und Slow-Motion-Apps nutzen. Sie setzt voraus, dass Absprung- und Landehaltung gleich sind (gestreckte Beine). Seit 01.12.2026 prüft eine zweite Schätzung aus der Absprunggeschwindigkeit genau diese Annahme, siehe [Gegenprobe](#gegenprobe-über-die-absprunggeschwindigkeit-01122026).

**Ablauf im Detektor:**

1. **Bereit:** Im Sprung-Test immer. Im Schritt-Modus erst nach mindestens 0,5 s ruhig stehen (|a| innerhalb ±0,8 m/s² um die kalibrierte Schwerkraft, Gyro < 0,3 rad/s).
2. **Abdruck:** innerhalb von 2 s nach der Ruhephase |a| > 12,3 m/s² (≈ 1,25 g).
3. **Absprung:** die erste Unterschreitung von 3,5 m/s² (≈ 0,36 g) innerhalb von 0,5 s nach dem letzten Abdruck-Sample. Kommt innerhalb von 80 ms wieder ein Sample > 12,3 m/s², drückt der Fuß noch: Die Suche nach dem Absprung beginnt neu, ohne Sperrzeit.
4. **Landung:** die letzte Überschreitung von 3,5 m/s² vor dem Aufprall (> 12,3 m/s²). Kurze Überschreitungen in der Luft beenden den Flug nicht. Bleibt |a| länger als 120 ms über 3,5 m/s², ohne dass ein Aufprall kommt, wird der Versuch ohne Höhe gemeldet.
5. Danach 0,8 s Sperrzeit.

Die Ruhephase im Schritt-Modus verhindert, dass die kurzen Flugphasen beim Joggen als Sprünge zählen. Im Sprung-Test hat der Nutzer Sprünge angekündigt, dort reicht Abdruck plus Freifall.

## Parameter

| Parameter | Wert | Bedeutung |
| --- | --- | --- |
| Freifall-Schwelle | 3,5 m/s² | Absprung und Landung |
| Abdruck/Aufprall | 12,3 m/s² | Abdruck vor dem Sprung, Bestätigung der Landung |
| Gültige Flugzeit | 0,12–0,85 s | entspricht ca. 1,8–89 cm |
| Mindestrate | 40 Hz | langsamere Samples → keine Höhe |
| Bereitschaftsfenster | 2 s | Zeit zwischen Ruhe und Abdruck (nur Schritt-Modus relevant) |
| Mindestflugzeit | 80 ms | Aufprall-Sample davor = Fuß drückt noch |
| Landewartezeit | 120 ms | so lange über 3,5 m/s² ohne Aufprall = keine Landung |
| `jumpFlightOffset` | 40 ms | wird von jeder gemessenen Flugzeit abgezogen, am Video gefittet (21.11.2026). Gültige Flugzeit und Mindestflugzeit gelten für die Rohzeit |

## Änderungen gegenüber dem Prototyp (07.11.2026)

**1. Abgeschnittene Spitzen machen die Höhe nicht mehr ungültig.** Der Prototyp verwarf jeden Sprung, bei dem eine Achse ±2 g erreichte. Bei der Landung erreicht der Kopf aber typischerweise mehrere g, damit hätte fast jeder echte Sprung keine Höhe bekommen. In die Höhe gehen nur die Zeitpunkte ein, an denen |a| die Schwelle von 0,36 g kreuzt. Ob die Spitze danach bei 2 g abgeschnitten wird, ändert an diesen Zeitpunkten nichts. Für Schritte und Wiederholungen bleibt die Clipping-Erkennung unverändert.

**2. Absprung und Landung werden zwischen zwei Samples interpoliert.** Bei 100 Hz lag der Zeitpunkt bisher bis zu 10 ms daneben, pro Ende. Die Höhe reagiert darauf empfindlich: `dh/dt = g·t/4`, bei 0,5 s Flugzeit sind 10 ms also rund 1,2 cm. Jetzt wird linear zwischen dem letzten Sample über und dem ersten unter der Schwelle interpoliert (und umgekehrt bei der Landung). Ein Test mit synthetischem Signal und vier verschiedenen Abtastphasen zeigt: Mit Interpolation liegt die Flugzeit innerhalb 1 ms, ohne lag sie 7 ms daneben.

**3. Kalibrier-Knopf `flightOffset`.** Am Ohr misst der Detektor die Flugzeit vermutlich etwas zu lang: Die 0,36-g-Schwelle wird kurz vor dem Abheben der Zehen unterschritten, und der Landestoß kommt am Kopf leicht verzögert an. Beides führt zu überschätzten Höhen. Wie groß der Fehler ist, kann nur ein Vergleich mit einer Referenz zeigen. Bis dahin steht der Wert auf 0.

## Erster Hardware-Test (13.11.2026)

**Aufbau:** 1 Person (JP), OpenEarable 2.0, ca. 100 Hz, App-Sprung-Test, keine Referenzmessung. 4 Sprünge in einer Session von 96 s. Die App zeigte für keinen Sprung eine Höhe an, nur „—“.

**Befund aus der Roh-CSV:** Alle vier Flugphasen sind klar sichtbar (|a| 0,6–2,5 m/s² über 0,37–0,42 s). Der Detektor hat sie aus drei Gründen verworfen:

1. **Ausholbewegung zu lang.** Von der letzten ruhigen Phase bis zum Abdruck vergingen ≥ 0,7 s, das Fenster war genau 0,7 s.
2. **Schein-Flug im Abdruck.** Beim Abdruck kommen einzelne Samples unter 3,5 m/s² vor (Vibration, z. B. 2,4 m/s² für 10 ms). Der Detektor wertete das als Absprung, verwarf den 10-ms-„Flug“ und setzte danach 0,8 s Sperrzeit. Der echte Flug fiel genau in diese Sperre.
3. **Keine Ruhephase.** Vor Sprung 3 bewegte sich der Kopf (Gyro 0,3–0,6 rad/s), und die Ruheprüfung nutzte fest 9,81 m/s², während dieses Earable in Ruhe 10,0–10,3 m/s² misst.

**Änderung:** Fenster 2 s, kurze Unterschreitungen ohne Sperrzeit verwerfen, Ruheprüfung gegen die kalibrierte Schwerkraft, im Sprung-Test keine Ruhepflicht.

**Ergebnis (Replay derselben Aufnahme):** 3 von 3 Sprüngen im kalibrierten Sprung-Test erkannt, geschätzt 17,1 / 21,4 / 16,4 cm (Flugzeit 0,373 / 0,418 / 0,366 s). Der 4. Sprung lag nach einer Pause, bevor neu kalibriert war, und wird absichtlich nicht gewertet. Ohne Referenz sagt das nichts über die Genauigkeit, nur über die Erkennung. Die Rohdaten bleiben lokal, ins Repo kommt ein synthetischer Test mit derselben Signalform.

## Erster Vergleich mit Slow-Motion-Video (13.11.2026)

**Aufbau:** 1 Person, 8 Sprünge in einer Session, OpenEarable 2.0 mit ca. 100 Hz, App-Version mit den Fixes vom 13.11. Referenz: Pixel-Slow-Motion von der Seite auf Fußhöhe, aufgenommen mit 240 fps (gespeichert mit 30 fps, `com.android.capture.fps=240`, also 1 Frame = 1/240 s). Abheben = letzter Frame mit Zehenkontakt, Landung = erster Frame mit Kontakt, abgelesen von Hand an vergrößerten Bildstreifen. Ablesefehler etwa ±2 Frames pro Ende (±8 ms). Die Zuordnung ist geprüft: Die Erkennungszeitpunkte der App liegen bei allen 8 Sprüngen höchstens 70 ms nach der Landung im Video. Auch die Abstände zwischen den Sprüngen stimmen auf unter 0,1 s überein. Damit ist bestätigt, dass das Video durchgehend mit 240 fps läuft.

| Nr | Flug Video | Flug App | Diff | Höhe Video | Höhe App | Diff |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 0,456 s | 0,405 s | −52 ms | 25,5 cm | 20,1 cm | −5,4 cm |
| 2 | 0,377 s | (0,201 s, verworfen) | – | 17,4 cm | – | – |
| 3 | 0,427 s | 0,339 s | −88 ms | 22,4 cm | 14,1 cm | −8,3 cm |
| 4 | 0,510 s | 0,368 s | −142 ms | 31,9 cm | 16,6 cm | −15,3 cm |
| 5 | 0,217 s | 0,231 s | +14 ms | 5,8 cm | 6,5 cm | +0,8 cm |
| 6 | 0,283 s | 0,339 s | +56 ms | 9,8 cm | 14,1 cm | +4,2 cm |
| 7 | 0,412 s | 0,370 s | −43 ms | 20,9 cm | 16,8 cm | −4,1 cm |
| 8 | 0,435 s | 0,255 s | −180 ms | 23,2 cm | 8,0 cm | −15,3 cm |

Über die 7 Sprünge mit App-Höhe: Bias der Flugzeit −62 ms, MAE 82 ms. Bias der Höhe −6,2 cm, MAE 7,6 cm.

**Beobachtungen:**

- Die App misst die Flugzeit im Mittel **kürzer**, nicht wie vermutet länger. Die Erwartung beim Anlegen von `flightOffset` war also falsch.
- Die Streuung ist zu groß für eine feste Korrektur. Die größten Fehler (Sprung 4 und 8, je −15 cm) haben die Sprünge, bei denen die Füße in der Luft weit hochgezogen sind (Standbild vom höchsten Punkt). Vermutung: Beim Anziehen der Beine wirkt eine Kraft auf den Rumpf, der Kopf ist dann nicht mehr im freien Fall und |a| steigt in der Luft über 3,5 m/s². Der Detektor sieht dadurch einen späteren Absprung oder eine frühere Landung. Sprung 2 (Flug in der IMU kurz unterbrochen) passt in dasselbe Bild.
- Die Kontaktzeit im Video ist bei hochgezogenen Beinen ebenfalls keine saubere Referenz für die Schwerpunkthöhe. Die Formel setzt gleiche Haltung bei Absprung und Landung voraus.

**Konsequenzen:**

- `flightOffset` bleibt vorerst bei 0. Vor einem Fit braucht es Sprünge mit einheitlicher Technik: Counter-Movement-Jump, Hände an der Hüfte, Beine in der Luft gestreckt.
- Ursache geklärt, siehe nächster Abschnitt.
- 1 Person und 8 Sprünge sind nur ein Plausibilitätscheck, keine Evaluation.

### Session 2 und Ursache der Abweichung (Auswertung 15.11.2026)

Session 2 derselben Person (9 Sprünge, Video `PXL_20261113_172540690`) wurde genauso ausgewertet. Die Zuordnung ist wieder eindeutig: Die Abstände zwischen den Landungen stimmen auf 0,03 s mit der App überein. Über beide Sessions (17 Sprünge, 16 davon mit App-Höhe):

| | App (Stand 13.11.) | Variante: erste Unterschreitung |
| --- | --- | --- |
| Bias Flugzeit | −51 ms | +14 ms |
| MAE Flugzeit | 75 ms | 40 ms |
| Max. Fehler Flugzeit | 180 ms | 80 ms |
| Bias Höhe | −5,2 cm | +1,1 cm |
| MAE Höhe | 6,9 cm | 3,9 cm |
| Max. Fehler Höhe | 15,3 cm | 9,3 cm |

**Ursache (aus den Roh-CSVs):** Die Landung ist in allen Sprüngen sauber: Der Freifall endet direkt mit dem Aufprall. Das Problem liegt beim Absprung. Nach dem letzten Abdruck-Sample pendelt |a| 0,1–0,2 s lang zwischen etwa 2 und 9 m/s², bevor es dauerhaft unter 3,5 m/s² bleibt. Der Fix vom 13.11. verwirft Unterschreitungen unter 80 ms und setzt den Absprung deshalb an den Beginn der langen Freifallphase, also zu spät. Die Vermutung von oben, dass hochgezogene Beine den Flug in der Luft unterbrechen, bestätigt sich so nicht.

**Variante:** Absprung = erste Unterschreitung von 3,5 m/s² nach dem letzten Sample über 12,3 m/s², Landung unverändert. Höhere Absprung-Schwellen (5–8 m/s²) verbessern nichts (MAE 39–47 ms). Seit 15.11. in der App umgesetzt, siehe nächster Abschnitt.

### Umbau des Detektors (15.11.2026)

Absprung und Landung wie oben unter „Ablauf“ beschrieben. Die alte Regel, kurze Unterschreitungen als Vibration zu verwerfen, ist ersetzt: Ob eine Unterschreitung Vibration war, entscheidet jetzt das nächste Abdruck-Sample, nicht ihre Dauer.

**Prüfung:** Replay der drei Roh-CSVs vom 13.11. durch die App-Algorithmen (mit der Kalibrierung aus dem JSON, wie live). Das Replay reproduziert die alten App-Werte exakt. Mit dem neuen Detektor:

| | vorher | nachher |
| --- | --- | --- |
| Sprünge mit Höhe | 16 von 17 | 17 von 17 |
| Bias Flugzeit | −51 ms | +20 ms |
| MAE Flugzeit | 75 ms | 40 ms |
| Max. Fehler Flugzeit | 180 ms | 81 ms |

Die erste Aufnahme (ohne Video) liefert weiterhin genau die 3 Sprünge des Sprung-Tests, ohne zusätzliche Erkennungen in den Schritt-Phasen. Die größten Restfehler (−75 und −81 ms) sind die beiden Sprünge mit stark hochgezogenen Beinen. Die meisten anderen liegen bei +40 bis +55 ms.

**`flightOffset` bleibt bei 0.** Ein Offset von etwa 35 ms würde den MAE auf denselben Daten auf etwa 30 ms senken. Das wäre aber an derselben einen Person gefittet und ausgewertet. Erst fitten, wenn Sprünge mehrerer Personen mit einheitlicher Technik vorliegen (Plan unter Evaluationsplan).

**Verworfen (Stand 15.11.):** Impuls-Methode (`h = v²/2g`) als zweite Schätzung. Die Abdruckphase ist bei ±2 g abgeschnitten (Maximum in den Aufnahmen 19,62 m/s²), die Geschwindigkeit wäre systematisch zu klein. Seit 01.12.2026 umgesetzt, nachdem die IMU auf ±8 g umgestellt wurde.

Werte, abgelesene Frames und Formeln liegen in einer Excel-Datei außerhalb des Repos (enthält Dateinamen der Videos). Die Rohdaten bleiben lokal.

## Gerätetest ohne Referenz (17.11.2026)

**Aufbau:** 1 Person (JP), OpenEarable 2.0, App-Stand `e5cdb78` (Absprung an der ersten Unterschreitung). Eine Sprung-Session von 31 s mit 7 Sprüngen, ca. 100 Hz (Median-Abstand 10 ms, größte Lücke 60 ms). **Keine Referenzmessung.** Subjektiver Eindruck der Testperson: Die Höhen wirken deutlich plausibler als vorher.

**App-Werte:** 4,1 / 11,2 / 25,8 / 26,5 / 2,5 / 6,6 / 11,7 cm (Flugzeit 0,14–0,46 s).

**Befund aus der Roh-CSV:**

- Jede der 7 Erkennungen fällt auf eine Freifallphase (|a| < 3,5 m/s² zusammenhängend 0,11–0,26 s). Es gibt keine Erkennung ohne Freifall und keine Freifallphase ab 0,1 s ohne Erkennung. Die einzige kürzere Phase (60 ms, zwischen Sprung 5 und 6) wird zu Recht nicht gezählt.
- Das Muster vom 15.11. ist wieder da: Nach dem Abdruck pendelt |a| 0,1–0,25 s zwischen 4 und 8 m/s², bevor der dauerhafte Freifall beginnt (Sprung 2, 3, 4, 7). Der Detektor zählt diese Phase zur Flugzeit, wie gegen das Video vom 13.11. festgelegt. Die zusammenhängende Freifallphase allein ist deshalb bei allen Sprüngen deutlich kürzer als die gemeldete Flugzeit.
- Bei den beiden kleinsten Sprüngen (2,5 und 4,1 cm) gibt es dieses Pendeln nicht. Ob das echte kleine Hüpfer waren, lässt sich ohne Referenz nicht sagen.

**Keine Parameteränderung.** Ohne Referenz lässt sich nur prüfen, ob Sprünge erkannt werden, nicht ob die Höhe stimmt. Jede Schwellenänderung auf Basis dieser Session wäre geraten. Die Video-Auswertung vom 15.11. bleibt die Grundlage, `flightOffset` bleibt bei 0. Nächster Schritt ist der Evaluationsplan unten mit Video oder Kontaktmatte.

## Video-Vergleich Session 4 und fester Offset (21.11.2026)

**Aufbau:** 1 Person (JP), OpenEarable 2.0, ca. 100 Hz (Median-Abstand 10 ms, größte Lücke 70 ms). App-Stand mit Absprung an der ersten Unterschreitung. 13 Sprünge in 44 s, von flach (≈ 1 cm) bis ≈ 28 cm. Referenz wie am 13.11.: Pixel-Slow-Motion von der Seite auf Fußhöhe. Gemessen wird vom letzten Frame mit Zehenkontakt bis zum ersten Frame mit Bodenkontakt, von Hand abgelesen (±2 Frames pro Ende, bei Sprung 13 standen die Füße am Bildrand, ±3). Im Video fehlt diesmal der Tag `capture.fps`. Die 240 fps sind trotzdem gesichert: Bei 240 fps stimmen die Abstände zwischen den Landungen auf ±15 ms mit den Erkennungszeitpunkten der App überein. Aus der Roh-CSV neu berechnet, ergeben sich exakt die Flugzeiten, die die App exportiert hat.

| Nr | Flug Video | Höhe Video | Flug App | Diff | Höhe App | Höhe mit 40 ms Offset | Diff |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 0,471 s | 27,2 cm | 0,514 s | +44 ms | 32,4 cm | 27,6 cm | +0,4 cm |
| 2 | 0,463 s | 26,2 cm | 0,514 s | +52 ms | 32,4 cm | 27,6 cm | +1,4 cm |
| 3 | 0,283 s | 9,8 cm | 0,372 s | +88 ms | 16,9 cm | 13,5 cm | +3,6 cm |
| 4 | 0,229 s | 6,4 cm | 0,299 s | +70 ms | 11,0 cm | 8,2 cm | +1,8 cm |
| 5 | 0,096 s | 1,1 cm | 0,171 s | +75 ms | 3,6 cm | 2,1 cm | +1,0 cm |
| 6 | 0,183 s | 4,1 cm | 0,263 s | +79 ms | 8,5 cm | 6,1 cm | +2,0 cm |
| 7 | 0,467 s | 26,7 cm | 0,496 s | +29 ms | 30,1 cm | 25,4 cm | −1,3 cm |
| 8 | 0,442 s | 23,9 cm | 0,465 s | +23 ms | 26,5 cm | 22,1 cm | −1,8 cm |
| 9 | 0,275 s | 9,3 cm | 0,320 s | +45 ms | 12,5 cm | 9,6 cm | +0,3 cm |
| 10 | 0,379 s | 17,6 cm | 0,406 s | +27 ms | 20,2 cm | 16,4 cm | −1,2 cm |
| 11 | 0,433 s | 23,0 cm | 0,468 s | +35 ms | 26,8 cm | 22,5 cm | −0,6 cm |
| 12 | 0,475 s | 27,7 cm | 0,500 s | +25 ms | 30,7 cm | 26,0 cm | −1,7 cm |
| 13 | 0,196 s | 4,7 cm | 0,250 s | +54 ms | 7,7 cm | 5,4 cm | +0,7 cm |

**Befund:** Die App misst **jeden** Sprung zu lang, im Mittel um 50 ms. Die Höhe liegt dadurch im Mittel 4,0 cm zu hoch (MAE 4,0 cm). Sprung 5 sah im Übersichtsbild zuerst wie eine Fehlerkennung aus. Im Zoom auf die Zehen ist aber ein echter, sehr flacher Flug von 23 Frames zu sehen. Die Testperson hat bestätigt, dass sie gesprungen ist.

**Woher der Fehler kommt:** Richtet man die Uhren von IMU und Video pro Session an den Landungen aus, liegt der IMU-Absprung in Session 4 bei allen 13 Sprüngen 37–74 ms vor dem Abheben der Zehen. Die Streuung (SD) beträgt nur 10 ms, die der Landungen 14 ms. Der Kopf ist also schon im Freifall, während die Zehen noch Bodenkontakt haben. Genau das war die Vermutung, mit der `flightOffset` am 07.11. angelegt wurde. Am 13.11. sah es anders aus, weil der damalige Absprung-Fehler (bis zu 0,18 s zu kurz) diesen Effekt überdeckt hat. In Session 1–2 streut der Absprung stärker (SD 36–46 ms). Dort war die Technik uneinheitlich, teils mit hochgezogenen Beinen.

### Entscheidung: fester Offset von 40 ms

Ausgewertet wurden alle 30 Sprünge mit Video (Session 1, 2 und 4, eine Person), die Flugzeit jeweils neu berechnet mit dem aktuellen Absprung. Damit sichtbar wird, ob eine Korrektur auf neue Daten übertragbar ist, wurde jede Variante an zwei Sessions gefittet und an der dritten geprüft (leave-one-session-out). Das Skript dazu liegt in der lokalen Auswertung (`ideas.py`).

| Variante | MAE Flugzeit (Test-Session) | größter Fehler |
| --- | --- | --- |
| ohne Korrektur | 44 ms | 88 ms |
| **fester Offset (Median)** | **26 ms** | 125 ms |
| zwei Offsets, klein/groß getrennt bei 0,35 s | 28 ms | 120 ms |
| Offset linear abhängig von der Flugzeit | 32 ms | 119 ms |

- Der Median-Fehler über alle 30 Sprünge beträgt 41 ms. Jeweils ohne eine Session gefittet, ergeben sich 38, 45 und 39 ms. Gewählt: **40 ms**.
- Mit 40 ms über alle 30 Sprünge: Flugzeit Bias −7 ms, MAE 25 ms. Höhe Bias −1,0 cm, MAE 2,2 cm (vorher +2,7 cm und 3,9 cm). Session 4 allein: MAE 19 ms bzw. 1,4 cm. Diese Werte sind auf denselben Daten gefittet und ausgewertet. Aussagekräftiger ist die Tabelle oben.
- Der größte Fehler steigt auf etwa 120 ms. Das sind die beiden Sprünge vom 13.11. mit stark hochgezogenen Beinen. Sie wurden schon vorher zu kurz gemessen, der Offset macht sie noch kürzer.
- Der Offset korrigiert nur den Wert. Die Grenzen für eine gültige Flugzeit (0,12–0,85 s) gelten weiter für die rohe Messzeit, damit flache Hüpfer wie Sprung 5 ihre Höhe behalten. Ein Replay der Aufnahmen vom 13.11. (Session 2), 17.11. und 21.11. liefert dieselben Sprünge mit Höhe wie vorher, jede Flugzeit ist genau 40 ms kürzer.

**Warum nicht abhängig von der Sprunghöhe:** Kleine Sprünge werden stärker überschätzt, im Median um 59 ms bei unter 0,35 s Flug und um 32 ms darüber. Der Zusammenhang ist aber nicht in allen Sessions da: deutlich in Session 4 (r = −0,67), schwach in Session 2 (−0,42), in Session 1 gar nicht (+0,11). Ein höhenabhängiger Offset lernt deshalb ein Muster, das nur in einer Session auftaucht. In der Tabelle oben schneidet er schlechter ab als der feste Offset, sogar beim Testen auf Session 4 selbst (28 statt 19 ms). Physikalisch wäre er plausibel: Bei schwachem Abdruck setzt der Freifall am Kopf früher ein, und bei kleinen Sprüngen kam die erkannte Landung in Session 4 15–30 ms später. Die Daten reichen nur noch nicht. Mit den drei Höhenstufen aus dem Evaluationsplan neu prüfen.

**Ebenfalls geprüft und verworfen:**

- Landeschwelle 2,0 statt 3,5 m/s²: MAE 44 → 40 ms, der Bias bleibt. Bringt weniger als der Offset.
- Absprungschwelle 2,5 statt 3,5 m/s²: Bias ≈ 0, aber MAE 44 ms und Einzelfehler bis 120 ms. In der Luft fällt |a| nicht bei jedem Sprung so tief.
- Höhere Schwellen (5–9,8 m/s²) machen die Flugzeit noch länger und den Fehler größer.

**Offen:**

- Alles stammt von einer Person. Der Offset ist zwischen Sessions geprüft, nicht zwischen Personen. Neu fitten, sobald der Evaluationsplan mit mehreren Personen läuft.
- Die y-Achse wird weiter bei ±2 g abgeschnitten (Session 4: 211 Samples bei −19,62 m/s²). Die Impuls-Methode bleibt deshalb blockiert. *Erledigt am 01.12.2026: Firmware auf ±8 g.*
- Der Replay von Session 1 (13.11.) liefert mit dem aktuellen Stand keine Sprünge, mit und ohne Offset (Kalibrierung am Ende fehlt). Mit dem Offset hat das nichts zu tun, ist aber noch zu klären.

**Export:** `algorithmVersion` ist jetzt `heuristic-2`. So lassen sich exportierte Flugzeiten mit Offset von älteren ohne Offset unterscheiden.

## Gegenprobe über die Absprunggeschwindigkeit (01.12.2026)

**Warum:** Die Flugzeit-Methode lässt sich austricksen. Wer in der Luft die Beine anzieht oder mit gebeugten Knien landet, ist länger in der Luft, ohne höher zu springen. In den Video-Sessions vom 13.11. waren das die größten Fehler (bis 15 cm). Die Absprunggeschwindigkeit hängt nur vom Abdruck ab, nicht davon, was danach passiert. Liegen beide Höhen weit auseinander, war die Technik nicht sauber.

**Voraussetzung: ±8 g.** Beim Abdruck erreicht der Kopf 2–3 g. Mit ±2 g war fast jeder Abdruck abgeschnitten (Session 2: alle 9 Sprünge, Session 5: 4 von 5 Sprüngen mit Samples an der Grenze in der Sekunde vor dem Absprung). Am 01.12.2026 hat der Lehrstuhl die Firmware auf ±8 g umgestellt. Bestätigt ist das für **OpenEarable-CBE6** (Session 6: Spitzen bis 4,3 g, in Ruhe 10,17 m/s²); ob weitere Geräte der Gruppe umgestellt sind, ist nicht festgehalten (`BMI160_ACCEL_RANGE_8G` plus beide Umrechnungsfaktoren in `BMX160.cpp` und `sensor_transport.c`). Ältere Aufnahmen sind deshalb für diese Methode nicht auswertbar.

**Ablauf im Detektor** (`_JumpDetector._track` und `_takeoffSpeed`):

1. **Nullpunkt:** die letzte ruhige Phase vor dem Sprung. Ruhig heißt: vertikale Beschleunigung unter 0,5 m/s² und Gyro unter 0,5 rad/s für mindestens 0,2 s. Dort ist die Geschwindigkeit null. Der Mittelwert der vertikalen Beschleunigung in dieser Phase ist der Offset und wird danach abgezogen.
2. **Integration:** Vertikale Beschleunigung (Projektion auf die per Gyro nachgeführte Lotrichtung, minus kalibrierte Schwerkraft) wird ab dem Nullpunkt aufintegriert (Trapezregel).
3. **Gleiche Grundlage wie die Flugzeit:** Die Integration endet an der erkannten Freifall-Unterschreitung (Absprung). Ab dort gilt der Kopf als im freien Fall, die Geschwindigkeit `v` sagt also eine rohe Flugzeit von `2v/g` voraus. Davon wird wie bei der Flugzeit-Methode `jumpFlightOffset` (40 ms) abgezogen. Für die Geschwindigkeit heißt das: `v − g · 0,04 / 2`. Ein sauberer Sprung ergibt so mit beiden Methoden dieselbe Höhe.

   *Korrigiert am 11.12.2026:* Vorher lief die Integration bis Absprung + 40 ms weiter. Das zieht im Freifall `g · 0,04` ab, also doppelt so viel. Die Absprung-Höhe lag dadurch für denselben Sprung rund 4 cm unter der Flugzeit-Höhe (synthetischer Sprung mit 0,53 s Flug: 25,0 statt 29,4 cm). Der synthetische Test war auf diesen Fehler abgestimmt und hat ihn deshalb nicht gefunden. Jetzt ist er physikalisch konsistent gebaut und verlangt, dass beide Höhen auf 1,5 cm übereinstimmen. Export seitdem `algorithmVersion: heuristic-4`.
4. **Höhe:** `h = v² / 2g`.
5. **Keine Schätzung**, wenn es keine ruhige Phase gibt, wenn diese mehr als 2,5 s vor dem Absprung liegt (Drift), oder wenn eine Achse vor dem Abheben die Messgrenze erreicht (≥ 98 % von 8 g).

**Abgleich:** Abweichung = Flugzeit-Höhe − Absprung-Höhe. Toleriert werden 5 cm oder 30 % der Absprung-Höhe, je nachdem, was größer ist. Liegt die Flugzeit-Höhe darüber, zeigt die App „Flight … too long · legs tucked?“, darunter „Flight … too short · early landing?“. Die Toleranz ist ein Platzhalter. Sie wird an der ersten Video-Session mit ±8 g festgelegt.

**Welche Höhe angezeigt wird:** weiterhin die Flugzeit-Höhe. Nur sie ist gegen Video geprüft (MAE 2,2 cm, 1 Person). Die Absprung-Höhe hat noch keine Referenz. Wenn sie sich im Video-Vergleich als mindestens gleich gut erweist, kann sie bei auffälligen Sprüngen den Wert ersetzen.

**Export:** `algorithmVersion: heuristic-3`. Jeder Sprung im JSON-Export enthält zusätzlich `takeoffSpeed` (m/s), `takeoffHeightCm` und `consistent`. Der Replay (`tool/replay_activity_trace.dart`) gibt dieselben Felder aus.

**Prüfung:**

- Synthetische Tests (`activity_engine_test.dart`, Gruppe „take-off speed cross-check“): Countermovement-Sprung mit bekannter Absprunggeschwindigkeit wird auf 0,08 m/s getroffen. Längere Flugzeit bei gleichem Abdruck wird markiert. Ein abgeschnittener Abdruck und fehlende Ruhephase liefern keine Geschwindigkeit, die Flugzeit-Höhe bleibt.
- Replay der alten ±2-g-Aufnahmen (1 Person, Session 2, 4, 5): Ruhephase gefunden bei 5 von 9, 5 von 13 bzw. 5 von 6 Sprüngen. Session 4 war eine schnelle Sprungfolge ohne Pausen. Die Absprung-Höhe liegt dort meist deutlich unter der Flugzeit-Höhe, wie es bei abgeschnittenem Abdruck zu erwarten ist. Der einzige fast unbeschnittene Abdruck (Session 5, Sprung 1, ein Sample an der Grenze) liefert 16,3 cm gegenüber 18,1 cm aus der Flugzeit. Das ist ein Plausibilitätscheck, keine Genauigkeitsaussage.
- Die Ruhe-Grenzen stammen aus denselben Aufnahmen (lokales Skript `quiet_check.py`): Mit den strengeren Grenzen 0,35 m/s², 0,3 rad/s und 0,25 s gab es in Session 4 nur vor 2 von 14 Freifallphasen eine Ruhephase.

### Erste Session mit ±8 g (09.12.2026)

**Aufbau:** 1 Person (JP), OpenEarable-CBE6 mit ±8 g, 100 Hz (größte Lücke 50 ms), App-Stand `2103def`, Sprung-Test mit 7 Sprüngen in 36 s. **Keine Referenzmessung**, Technik nicht festgelegt („grobe Session“).

**Befund:**

- Der Messbereich passt: Abdruck-Spitzen 3,3–3,6 g, maximal 4,3 g, kein Sample an der Grenze. Ruhe 10,17 m/s², wie in den älteren Aufnahmen (die IMU misst etwa 3,6 % zu hoch, die Kalibrierung gleicht das aus).
- Flugzeit-Höhen 7–19 cm, alle 7 Sprünge erkannt.
- Eine Ruhephase gab es nur vor 3 von 7 Sprüngen.
- Mit der korrigierten Formel (Replay): Sprung 6 passt (Flugzeit 19,0 cm, Absprung 20,5 cm). Sprung 2 (13,4 gegenüber 1,8 cm) und Sprung 7 (10,9 gegenüber 5,0 cm) werden markiert. Ob dort die Beine angezogen waren, ist nicht bekannt.
- In den Rohdaten von Sprung 2 bleibt |a| nach dem letzten kräftigen Abdruck noch etwa 0,25 s bei 0,3–0,5 g, bevor die Freifall-Schwelle erreicht wird. Das ist die Pendelphase, die schon am 15.11. auffiel. Der Kopf ist in dieser Zeit nicht im freien Fall, die Integration verliert dort Geschwindigkeit. Vermutlich ist das der Hauptgrund für die zu kleinen Absprung-Höhen. Ohne Video ist das aber nicht belegt.

Lokale Auswertung: `takeoff_check.py` (Rohdaten bleiben lokal).

**Offen:**

- Erste Session mit ±8 g und 240-fps-Video, vor jedem Sprung etwa 1 s still stehen: Genauigkeit der Absprung-Höhe, Toleranz festlegen, ein paar Sprünge absichtlich mit angezogenen Beinen.
- Die Kopfgeschwindigkeit ist nicht die Schwerpunktgeschwindigkeit. Streckt sich der Rumpf beim Abdruck stärker als die Beine, ist sie größer. Ob das systematisch ist, zeigt erst der Video-Vergleich.
- Schritte und Wiederholungen behandeln Werte über 19,4 m/s² weiter als harten Stoß (alte 2-g-Grenze), damit sich ihr Verhalten nicht ändert. Ob die Grenze mit ±8 g fallen kann, z. B. für Laufschritte, ist ungeprüft.
- Die App dekodiert das kompakte IMU-Format seit 01.12.2026 mit dem 8-g-Faktor. Dafür liegt `open_earable_flutter` 2.5.0 gepatcht unter [`open_wearable/third_party/`](../../open_wearable/third_party/open_earable_flutter/README.md). Ein Earable mit Standard-Firmware (±2 g) liefert damit viermal zu große Werte, der Tracker meldet dann „IMU range mismatch · check firmware“. Am Gerät noch nicht nachgetestet.

## Verworfene Alternativen

- **Abhebegeschwindigkeit integrieren** (`h = v²/2g`) als Ersatz für die Flugzeit: Seit 01.12.2026 als Gegenprobe umgesetzt (siehe oben), aber noch nicht als Hauptwert, weil die Referenz fehlt.
- **Doppelte Integration der Kopfbewegung:** Driftet schnell, und die Kopfhöhe ist nicht die Schwerpunkthöhe, weil Rumpf und Knie mitarbeiten.
- **ML-Regressor:** Ohne Datensatz nicht trainierbar. Erst sinnvoll, wenn die Flugzeit-Methode einen systematischen Restfehler zeigt.

## Bekannte Grenzen

- Landet jemand mit stark gebeugten Knien, wird die Flugzeit länger und die Höhe überschätzt. Das ist eine Eigenschaft der Methode, nicht des Sensors.
- Die Schwellen sind an einer einzigen Hardware-Aufnahme (1 Person) und synthetischen Signalen geprüft.
- Messbereich: bis 30.11.2026 ±2 g (Firmware-Standard), seit 01.12.2026 ±8 g auf umgestellten Earables (bestätigt: OpenEarable-CBE6). Ein Earable mit Standard-Firmware liefert in der angepassten App falsche Werte und kalibriert nicht.
- Referenz bisher nur Video von einer Person (30 Sprünge). Dort ist die Flugzeit am Ohr systematisch etwa 40 ms zu lang, das korrigiert `jumpFlightOffset`. Ob das für andere Personen gilt, ist offen.

## Evaluationsplan

**Referenz:** Slow-Motion-Video mit 240 fps von der Seite, Kamera auf Fußhöhe. Flugzeit = Anzahl Frames zwischen dem letzten Frame mit Bodenkontakt und dem ersten Frame mit Bodenkontakt, geteilt durch 240 (Auflösung ≈ 4 ms, ca. 0,5 cm). Das ist kostenlos und in der Literatur gegen Kraftmessplatten validiert (My-Jump-Methode). Falls der Lehrstuhl eine Kontaktmatte hat, ist die besser.

**Ablauf je Person:** Counter-Movement-Jumps mit Händen an der Hüfte, 3 Höhenstufen (niedrig, mittel, maximal), je 5 Sprünge. Dazu ein paar Squat Jumps aus der Hocke und als Negativkontrolle Hüpfen auf der Stelle und Joggen.

**Metriken:**

- Mittlerer absoluter Fehler (MAE) und Bias der Höhe in cm, Bland-Altman-Diagramm
- Anteil der Sprünge mit gültiger Höhe (Abdeckung) und Anteil verpasster Sprünge
- Falsch erkannte Sprünge in den Negativkontrollen

**Vorgehen:** `jumpFlightOffset` (Stand: 40 ms aus einer Person) auf einigen Personen neu fitten (Median der Flugzeit-Differenz), auf den übrigen auswerten. Die App bietet dafür schon den Study-Modus mit Referenzhöhe und exportiert Roh-CSV. Mit `dart run tool/replay_activity_trace.dart <session.csv>` lässt sich jede Aufnahme mit geänderten Parametern erneut auswerten.
