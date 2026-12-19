# AGENTS.md · Imager

Si applicano anche le [regole del workspace](../AGENTS.md).

- Esegui Git dal fork locale. `origin` è il fork TrustDome e `upstream` il Raspberry Pi Imager. Registra base upstream e delta TrustDome.
- Riproduci la toolchain di `BUILDING.md` e verifica il riferimento al catalogo, il digest atteso, l’immagine e la destinazione di scrittura. Usa file/dischi sintetici nei test. Scrittura su dispositivo fisico e packaging richiedono autorizzazione applicabile.
- Separa piattaforme e stato del collaudo Linux/Windows/macOS. Escludi i sorgenti di build e fetch dell’SDK dalle analisi del workspace mantenendo il perimetro del fork.
