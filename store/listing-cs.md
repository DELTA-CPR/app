# Game of Tag

## App Store Connect

**Název:** Game of Tag  
**Podtitul:** Týmová hra s ArUco kartami

## Google Play Console

**Název:** Game of Tag  
**Krátký popis:** Zahraj si týmovou hru s kamerou, domácí základnou a náhodnými powerupy.

## Popis pro oba obchody

Proměň vytištěné ArUco karty v týmovou hru. Jeden z vás založí lobby a ostatní se připojí kódem. Připravte karty pro hráče, rozmístěte základny a určete, kde budou čekat powerupy.

Během zápasu telefon rozpoznává označené soupeře pomocí kamery. Po vyřazení tě podle pravidel zápasu vrátí do hry časovač nebo sken vlastní či neutrální základny.

Jako správce vybereš efekty dostupné v zápase. Markeru můžeš přiřadit konkrétní powerup nebo ho nechat náhodný. Kdo náhodný marker sebere jako první, zjistí na displeji, jakou odměnu získal.

Ke hře potřebujete spoluhráče, telefony s kamerou, připojení k hernímu serveru a vytištěné karty.

## Zásady ochrany soukromí

https://gameoftag.slavetraders.tech/privacy.html

## Podklady pro formulář Data safety

- Herní server zpracovává přezdívku a identifikátory hráče a propojení se zařízením pro funkčnost hry. Do aktivity v aplikaci patří herní akce a výsledky. Údaje zůstávají na serveru i po opuštění lobby.
- Kamera slouží ke skenování a místní detekci. Herní server přijímá identifikátory a herní události. Snímky ani zvuk hra na server neposílá.
- Androidová čtečka QR kódů používá Google ML Kit. Při vyplňování identifikátorů a diagnostiky zahrňte i identifikátor instalace a metriky užití, zařízení, aplikace, výkonu a chyb podle [přehledu výrobce](https://developers.google.com/ml-kit/android-data-disclosure).
- Pro žádosti o odstranění údajů je na veřejné stránce postup a kontakt vydavatele. Produkční spojení s API i přenos diagnostiky ML Kit používají HTTPS.
