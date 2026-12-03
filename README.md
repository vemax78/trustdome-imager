# TrustDome Imager

TrustDome Imager prepara le microSD dei gateway TrustDome. Seleziona il modello, la release firmware e la scheda da scrivere. L’applicazione scarica l’immagine, la scrive e verifica il risultato.

## Catalogo firmware

Il catalogo predefinito è `https://registry.trustdome.it/firmware/imager.json`. Usa il formato Imager v4 e prevede un elenco di release attive per modello. Ogni voce punta all’immagine completa per microSD.

Per verificare un altro catalogo, passa `--repo` seguito dall’URL o dal percorso di un manifest locale. Puoi cambiare sorgente anche dalle opzioni dell’applicazione. Le build TrustDome non inviano statistiche di download per impostazione predefinita.

## Sviluppo

Inizializza le dipendenze Git con `git submodule update --init --recursive`. Le istruzioni di compilazione sono in [BUILDING.md](BUILDING.md).

Il progetto deriva da [Raspberry Pi Imager](https://github.com/raspberrypi/rpi-imager). Il motore di scrittura e i componenti originali mantengono le rispettive attribuzioni e licenze. Vedi [license.txt](license.txt).
