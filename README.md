# Most Družiny Severu

Malý skript pre officerov gildy **Družina Severu** (WoW Forever). Beží na PC officera a posiela na web [druzinaseveru.eu](https://druzinaseveru.eu) dáta, ktoré web inak nevidí:

- **EPGP** zo súboru addonu NikoDruzina,
- **roster gildy** s rankami, ktorý addon officera zapíše pri odhlásení alebo `/reload` (web podľa neho nastaví roly na Discorde do minúty, Battle.net ukazuje zmeny asi o 15 minút neskôr),
- **ceny z AH** z TSM desktop app (ak ju máš).

Celý skript je jeden súbor [`DruzinaSeveru-Most.ps1`](DruzinaSeveru-Most.ps1), asi 350 riadkov PowerShellu, ktorý je súčasťou Windows. Pred spustením si ho pokojne celý prečítaj.

---

## Čo skript robí a čo nie

**Číta len tieto dva súbory:**

| Súbor | Čo v ňom je |
|---|---|
| `WoW Forever\WTF\Account\<účet>\SavedVariables\NikoDruzina.lua` | EPGP záznamy a roster gildy z addonu NikoDruzina |
| `WoW Forever\Interface\AddOns\TradeSkillMaster_AppHelper\AppData.lua` | ceny z AH, ktoré sťahuje TSM desktop app |

Pri prvom spustení ešte nájde priečinok hry (z registra Windows alebo bežných ciest, inak sa ťa spýta).

**Posiela len na `https://druzinaseveru.eu`:**

- `NikoDruzina.lua`, keď sa zmení (po `/reload` alebo odhlásení),
- ceny TSM, len keď sú novšie než tie, ktoré už web má (pri viacerých officeroch stačí jeden upload),
- raz za 5 minút krátke hlásenie: verzia skriptu a či našiel oba súbory (officeri to vidia na webe).

**Nerobí:**

- nič nezapisuje do priečinka hry,
- neotvára iné súbory,
- nepracuje s heslami ani s Battle.net účtom,
- neposiela nič inam.

Každé odoslanie zapíše do logu (`%APPDATA%\DruzinaSeveru\most.log`, z ikony **Otvoriť log**).

## Kľúč

Na webe si v **Officer → Most** vytvoríš osobný kľúč. Kľúč:

- smie **len nahrávať**: EPGP ani nič iné ním prečítať nejde,
- prestane platiť, keď stratíš officerskú rolu,
- ktorýkoľvek officer ho na webe môže kedykoľvek zrušiť.

Skript ho uloží zašifrovaný cez Windows (DPAPI): prečíta ho len tvoj účet na tomto PC.

## Inštalácia

1. Stiahni `DruzinaSeveru-Most.ps1` (z webu v **Officer → Most** alebo z tohto repozitára) do vlastného priečinka, napríklad `Dokumenty\Most`.
2. **Over, že máš presne ten súbor.** V PowerShelli v tom priečinku spusti:

   ```powershell
   Get-FileHash DruzinaSeveru-Most.ps1
   ```

   SHA256 sa musí zhodovať s tým, ktorý je na webe v **Officer → Most**.
3. Na webe si vytvor kľúč.
4. Spusti skript:

   ```powershell
   powershell -ExecutionPolicy Bypass -File DruzinaSeveru-Most.ps1
   ```

   Pri prvom spustení si vypýta kľúč, nájde priečinok WoW Forever a ponúkne spúšťanie s Windowsom. Potom beží ako ikona pri hodinách.

`-ExecutionPolicy Bypass` platí len pre toto jedno spustenie a nastavenia Windowsu nemení. Skript nie je podpísaný certifikátom (ten stojí stovky eur ročne), preto ho Windows inak nespustí.

## Ikona pri hodinách

| Položka | Čo robí |
|---|---|
| **Stav** | ukáže, či je spojenie s webom v poriadku a či skript našiel súbory |
| **Skontrolovať teraz** | pošle zmeny hneď, bez čakania |
| **Otvoriť log** | zoznam všetkých odoslaní |
| **Otvoriť stránku Most** | otvorí web |
| **Spúšťať s Windowsom** | zapne alebo vypne automatické spúšťanie |
| **Ukončiť** | zastaví skript |

Ak na PC chýba TSM desktop app, skript ťa raz upozorní. EPGP a roster posiela ďalej, len ceny nie.

## Ďalšie možnosti spustenia

```powershell
# znova zadať kľúč alebo priečinok hry
powershell -ExecutionPolicy Bypass -File DruzinaSeveru-Most.ps1 -Setup

# jedna kontrola bez ikony, výsledok sa vypíše
powershell -ExecutionPolicy Bypass -File DruzinaSeveru-Most.ps1 -Once
```

## Odinštalovanie

1. Ukonči skript z ikony (**Ukončiť**).
2. Zmaž súbor `DruzinaSeveru-Most.ps1`.
3. Zmaž priečinok `%APPDATA%\DruzinaSeveru`. Sú v ňom nastavenia, zašifrovaný kľúč a log.
4. Ak si zapol spúšťanie s Windowsom, zmaž aj zástupcu *Most Druziny Severu* v priečinku `shell:startup`, alebo to predtým vypni z ikony.
5. Na webe zruš svoj kľúč v **Officer → Most**.

## Licencia

MIT, pozri [LICENSE](LICENSE). Autor: Nikowsky.
