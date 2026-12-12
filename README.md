# Most Družiny Severu

Malý skript pre officerov gildy **Družina Severu** (WoW Forever). Beží na PC officera a posiela na web [druzinaseveru.eu](https://druzinaseveru.eu) dáta, ktoré web inak nevidí:

- **EPGP** zo súboru addonu NikoDruzina,
- **roster gildy** s rankami, ktorý addon officera zapíše pri odhlásení alebo `/reload` (web podľa neho nastaví roly na Discorde do minúty, Battle.net ukazuje zmeny asi o 15 minút neskôr),
- **ceny z AH** z TSM desktop app alebo z addonu Auctionator (stačí jedno z nich, môžu byť aj oba).

Opačným smerom nesie **najbližšie raidy** z webu do addonu NikoDruzina (prihlásení, finálny roster, náhradníci). Robí to len most officera v ranku Herkonungr, Jarl alebo Hersir, addon ich potom rozošle celej gilde.

V repozitári sú tri súbory:

| Súbor | Čo to je |
|---|---|
| [`DruzinaSeveru-Most.ps1`](DruzinaSeveru-Most.ps1) | celý skript: asi 800 riadkov PowerShellu, ktorý je súčasťou Windows |
| [`Spustit Most.cmd`](Spustit%20Most.cmd) | pár riadkov, ktoré skript spustia dvojklikom (bez okna) |
| [`most.ico`](most.ico) | znak Družiny Severu pre ikonu pri hodinách |

V repozitári je aj [`CHANGELOG.md`](CHANGELOG.md) (zmeny po verziách) a [`SHA256SUMS.txt`](SHA256SUMS.txt) (kontrolné súčty súborov).

Skript a spúšťač si pred spustením pokojne celé prečítaj (pravý klik → Upraviť alebo Otvoriť v Poznámkovom bloku).

---

## Inštalácia

1. Na webe v **Officer → Most** stiahni `DruzinaSeveru-Most.zip`.
2. Pravým klikom na ZIP vyber **Extrahovať všetko**.
3. V rozbalenom priečinku dvakrát klikni na **`Spustit Most.cmd`**.
   - Windows sa môže spýtať, či spustiť súbor z internetu. Potvrď.
   - Ak sa ukáže modré okno **„Windows chránil váš počítač“**, klikni **Ďalšie informácie → Spustiť aj tak**. Skript nie je podpísaný certifikátom (ten stojí stovky eur ročne), preto Windows varuje.
4. Most ukáže okno s kódom a otvorí web s tým istým kódom. Ak nie si na webe prihlásený, prihlás sa cez Discord. Over, že kód sedí, a klikni **Povoliť tento počítač**.
5. Most potom beží ako ikona Družiny Severu pri hodinách (bez okna) a spúšťa sa so systémom Windows. Vypnúť to môžeš v menu ikony (**Spustat s Windowsom**).

Pri prvom spustení sa skript skopíruje do `%APPDATA%\DruzinaSeveru` a pridá sa do ponuky Štart (**Most Druziny Severu**). Stiahnutý priečinok potom môžeš zmazať.

**Nová verzia:** stiahni nový ZIP a znova dvakrát klikni na `Spustit Most.cmd`. Ak most práve beží, najprv ho ukonči cez ikonu.

## Čo skript robí a čo nie

**Číta len tieto tri súbory:**

| Súbor | Čo v ňom je |
|---|---|
| `WoW Forever\WTF\Account\<účet>\SavedVariables\NikoDruzina.lua` | EPGP záznamy a roster gildy z addonu NikoDruzina |
| `WoW Forever\Interface\AddOns\TradeSkillMaster_AppHelper\AppData.lua` | ceny z AH, ktoré sťahuje TSM desktop app |
| `WoW Forever\WTF\Account\<účet>\SavedVariables\Auctionator.lua` | ceny z AH z posledného veľkého skenu Auctionatora |

Z `Auctionator.lua` vystrihne a pošle **len cenovú databázu** a čas posledného veľkého skenu. História tvojich predajov, nákupné zoznamy, posledné hľadania ani nastavenia z neho nikdy neodídu.

Pri prvom spustení ešte nájde priečinok hry (z registra Windows alebo bežných ciest, inak sa ťa spýta).

**Zapisuje do priečinka hry len jeden súbor:** `Interface\AddOns\NikoDruzina\RaidData.lua` s najbližšími raidmi (len Herkonungr, Jarl a Hersir). Most drží u webu jednu otvorenú požiadavku a web odpovie hneď po zmene raidu (prihláška, roster). Hra súbor načíta pri prihlásení alebo po `/reload`.

**Posiela len na `https://druzinaseveru.eu`:**

- `NikoDruzina.lua`, keď sa zmení (po `/reload` alebo odhlásení),
- ceny TSM, len keď sú novšie než tie, ktoré už web má (pri viacerých officeroch stačí jeden upload),
- ceny z Auctionatora, len po novom veľkom skene, ktorý je novší než ten na webe,
- raz za 5 minút krátke hlásenie: verzia skriptu, či našiel `NikoDruzina.lua` a v koľkých účtoch WoW, stav cien TSM a Auctionatora (čas posledného skenu). Officeri to vidia na webe.
- pri párovaní názov počítača (`%COMPUTERNAME%`), aby officeri na webe vedeli, ktorý počítač povoľujú.

Raidy, remeselníkov a raidový progres dostáva z webu ako **dáta (JSON)**, nie ako kód. Súbor `RaidData.lua` zapíše most sám a obsahuje len tabuľky, čísla a texty: ani zneužitý web by cez most nedostal do hry žiadny kód.

Komunikuje len cez **HTTPS**. Sieť beží na pozadí, takže ikona nezamrzne ani pri pomalom webe.

**Nerobí:**

- do priečinka hry nezapisuje nič okrem `RaidData.lua`,
- neotvára iné súbory,
- nepracuje s heslami ani s Battle.net účtom,
- neposiela nič inam.

Okrem vlastného priečinka `%APPDATA%\DruzinaSeveru` (kópia skriptu, ikona, nastavenia, log) vytvorí len zástupcu v ponuke Štart a zástupcu na spúšťanie s Windowsom (ten môžeš v menu ikony vypnúť).

Most sa spúšťa cez `conhost.exe --headless`, aby sa neotvorilo okno: Windows 11 inak otvára PowerShell vo Windows Terminal, ktorý by ostal otvorený, kým most beží.

Každé odoslanie zapíše do logu (`%APPDATA%\DruzinaSeveru\most.log`, z ikony **Otvorit log**).

## Povolenie a kľúč

Pri povolení na webe vznikne pre tento počítač osobný kľúč. Skript si ho vyzdvihne sám, takže ho nikto nekopíruje. Kľúč:

- smie **len nahrávať** a čítať najbližšie raidy pre addon (a to len v ranku Herkonungr, Jarl alebo Hersir): EPGP ani nič iné ním prečítať nejde,
- prestane platiť, keď stratíš officerskú rolu,
- ktorýkoľvek officer ho na webe v **Officer → Most** môže kedykoľvek zrušiť.

Skript ho uloží zašifrovaný cez Windows (DPAPI): prečíta ho len tvoj účet na tomto PC.

## Ikona pri hodinách

Pravým klikom na ikonu:

| Položka | Čo robí |
|---|---|
| **Stav** | ukáže, či je spojenie s webom v poriadku, či skript našiel súbory a kedy naposledy zapísal raidy |
| **Skontrolovat teraz** | pošle zmeny hneď, bez čakania |
| **Znova sparovat s webom** | nové povolenie na webe (keď kľúč niekto zrušil alebo si stratil officerskú rolu a dostal ju späť); ponúkne sa aj samo v bubline |
| **Otvorit log** | zoznam všetkých odoslaní |
| **Otvorit stranku Most** | otvorí web |
| **Spustat s Windowsom** | zapne alebo vypne automatické spúšťanie |
| **Odinstalovat** | odstráni most z tohto počítača (pozri nižšie) |
| **Ukoncit** | zastaví most, spustíš ho znova z ponuky Štart |

Ak na PC nie je TSM desktop app ani Auctionator, skript ťa raz upozorní. EPGP a roster posiela ďalej, len ceny nie.

## Odinštalovanie

Ikona pri hodinach → **Odinstalovat**. Most:

- zmaže zástupcov v ponuke Štart a pri spustení Windows,
- zmaže priečinok `%APPDATA%\DruzinaSeveru` (kópiu skriptu, nastavenia, kľúč a log),
- zruší svoj kľúč na webe. Ak web práve nie je dostupný, most to povie ešte pred zmazaním a kľúč potom zrušíš na webe v **Officer → Most**.

Súbory hry sa nemenia (posledný `RaidData.lua` ostane, addon ho len prečíta).

## Pre pokročilých

```powershell
# jedna kontrola bez ikony, výsledok sa vypíše
powershell -ExecutionPolicy Bypass -File DruzinaSeveru-Most.ps1 -Once

# znova povoliť na webe alebo znova nájsť priečinok hry
powershell -ExecutionPolicy Bypass -File DruzinaSeveru-Most.ps1 -Setup

# bez prehliadača: kľúč vytvorený ručne na webe (Officer -> Most -> Pre pokročilých)
powershell -ExecutionPolicy Bypass -File DruzinaSeveru-Most.ps1 -Key <kluc>
```

Na overenie, že máš presne ten súbor ako na webe, spusti `Get-FileHash DruzinaSeveru-Most.ps1`. SHA256 musí sedieť s hodnotou na webe v **Officer → Most → Pre pokročilých**.

## Licencia

MIT, pozri [LICENSE](LICENSE). Autor: Nikowsky.
