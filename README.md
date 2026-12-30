# O'GYM demo

Neoficiální ukázka členské appky pro fitko O'GYM v Liberci. S fitkem není nijak spojená, logo a název patří jemu.

Nativní SwiftUI, iOS 26.1 a novější, světlý i tmavý vzhled s přepínačem nahoře.

- **Domů:** logo je kotouč, který funguje jako ukazatel. Vnější kruh je permanentka, vnitřní dnešní kcal, tečka otevře kartu na vstup. Naklání se s telefonem a jde roztočit prstem.
- **Permanentky:** šest položek z ceníku na [o-gym.cz](https://o-gym.cz) (prosinec 2026). Nic se neplatí.
- **Jídlo:** zápis textem, fotkou nebo čárovým kódem, denní cíl a týden.

Data zůstávají v telefonu. Popis nebo fotka jídla se posílá na server, který vrátí odhad hodnot. Čárové kódy hledá Open Food Facts.

## Build

Xcode projekt se generuje přes [XcodeGen](https://github.com/yonaskolb/XcodeGen): `xcodegen generate`.
GitHub Actions při každém pushi sestaví nepodepsané `OGym.ipa`. Screenshoty a testy ze simulátoru se pouští ručně: `gh workflow run ios.yml -f part=light` (nebo `dark`, `motion`, `all`).

Písmo Outfit je pod licencí SIL OFL (`OGym/Fonts/OFL-Outfit.txt`).
