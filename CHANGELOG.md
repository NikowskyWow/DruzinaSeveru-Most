# Changelog Mostu Družiny Severu

## 1.5.1 (2026-12-12)
- Oprava: uloženie nastavení (Spustat s Windowsom, prvé spustenie, Znova sparovat s webom) padalo s chybou "The path is not of a legal form".

## 1.5.0 (2026-12-12)
- Raidy, remeselníkov a progres dostáva z webu ako dáta (JSON); `RaidData.lua` zapíše most sám (len tabuľky, čísla, texty). Žiadny kód zo servera sa do hry nedostane.
- Sieť beží na pozadí (dve vlákna): ikona a menu nezamrznú ani pri pomalom webe alebo veľkom uploade.
- **Znova sparovat s webom** v menu ikony; ponúkne sa aj samo, keď web kľúč odmietne.
- Každá kontrola zvlášť: chyba v cenách z AH nezastaví EPGP ani roster.
- Nastavenia sa zapisujú cez dočasný súbor (prerušený zápis nepokazí kľúč).
- Druhý spustený most nič neinštaluje ani nepáruje, len povie, že most už beží.
- Odinštalovanie upozorní, keď sa kľúč na webe nepodarilo zrušiť.
- Len HTTPS (okrem lokálneho testovacieho webu), parovanie otvorí len stránku webu.
- Uvítacia bublina hovorí, že most sa spúšťa s Windowsom a ako to vypnúť.

## 1.4.0 (2026-12-12)
- Spúšťa sa bez okna aj na Windows 11 (`conhost.exe --headless`), so systémom Windows predvolene, ikona Družiny Severu.

## 1.3.0 (2026-12-12)
- Raidy pre addon NikoDruzina (long polling, `RaidData.lua`).

## 1.2.0
- Ceny z Auctionatora (len veľký sken, len cenová databáza).

## 1.1.0
- Spustenie dvojklikom, párovanie cez prehliadač, ponuka Štart, odinštalovanie.
