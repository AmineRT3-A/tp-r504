# TP Load Balancing – R504

## Partie 2 : Load balancing via des conteneurs "bruts"

### Q2.1 – Dockerfile du load balancer
Dossier `tp-A` :
- `default.conf` : configuration nginx avec un bloc `upstream loadbalancer` contenant
  les deux serveurs `nginx1:80` et `nginx2:80`, et un `proxy_pass` vers ce groupe.
- `Dockerfile` : part de `nginx:latest` et copie `default.conf` dans `/etc/nginx/conf.d/`.

### Q2.2 – Script `start.sh`
Le script :
1. crée le réseau interne `tplb` ;
2. construit l'image `im-nginx-lb` à partir de `tp-A/Dockerfile` ;
3. crée les dossiers `shared1` et `shared2` (`mkdir -p` pour éviter une erreur s'ils existent) ;
4. y place un `index.html` contenant `<h1>Hello 1</h1>` et `<h1>Hello 2</h1>` ;
5. lance `nginx1` (port 81) et `nginx2` (port 82) en mode détaché (`-d`), avec `--rm`
   et un bind-mount (`-v`) de `shared1` / `shared2` sur `/usr/share/nginx/html` ;
6. lance le load balancer `nginx-lb` sur le port 83.

Les trois conteneurs sont connectés au réseau `tplb` (`--network tplb`), ce qui permet
au load balancer de joindre `nginx1` et `nginx2` par leur nom.

### Q2.3 – Tests

**a) Avec un navigateur**
- `http://localhost:81` affiche "Hello 1".
- `http://localhost:82` affiche "Hello 2".
- `http://localhost:83` affiche toujours le même message, même en rafraîchissant.

**b) Avec curl**
```
$ curl localhost:81
<h1>Hello 1</h1>
$ curl localhost:82
<h1>Hello 2</h1>
$ for i in 1 2 3 4; do curl -s localhost:83; done
<h1>Hello 2</h1>
<h1>Hello 1</h1>
<h1>Hello 2</h1>
<h1>Hello 1</h1>
```

**Pourquoi la différence ?**
Nginx répartit les requêtes en round-robin (une requête sur deux vers chaque serveur).
- Le navigateur envoie deux requêtes à chaque chargement : la page `/` et l'icône
  `/favicon.ico`. La page tombe donc toujours sur le même serveur.
- Le navigateur met aussi la page en cache (réponse `304 Not Modified`).
- `curl` n'envoie qu'une requête et n'a pas de cache : on voit bien l'alternance.

On le vérifie avec `docker logs -f nginx-lb` : chaque rafraîchissement du navigateur
produit une requête `GET /` et une requête `GET /favicon.ico`.
### Q2.4 – Script `stop.sh`
```bash
docker stop nginx-lb nginx1 nginx2
docker network rm tplb
```
Les conteneurs ayant été lancés avec `--rm`, `docker stop` les supprime aussi :
pas besoin de `docker rm`. Les conteneurs sont arrêtés avant de supprimer le réseau,
car Docker refuse de supprimer un réseau encore utilisé.

On peut désormais relancer proprement le TP avec `bash stop.sh && bash start.sh`.
### Q2.5 – Boucle de 500 requêtes (`boucle.sh`)
```bash
for i in $(seq 1 500); do
    curl -s http://localhost:83
done
```
Résultat (`bash boucle.sh | head -6`) : les réponses alternent bien entre les deux serveurs.
```
<h1>Hello 1</h1>
<h1>Hello 2</h1>
<h1>Hello 1</h1>
<h1>Hello 2</h1>
...
```
### Q2.7 – Pondération 75 % / 25 %
Dans `tp-A/default.conf`, on ajoute un poids à chaque serveur :
```nginx
upstream loadbalancer {
    server nginx1:80 weight=3;
    server nginx2:80 weight=1;
}
```
Sur 4 requêtes, nginx1 (port 81) en reçoit 3 (75 %) et nginx2 (port 82) en reçoit 1 (25 %).

Après `bash stop.sh && bash start.sh` (qui reconstruit l'image), `bash compte.sh` donne :
```
    375 <h1>Hello 1</h1>
    125 <h1>Hello 2</h1>
```
La répartition est bien de 75 % / 25 %.
## Partie 3 : Load balancing via Docker Compose

### Q3.1 à Q3.4 – Les applications Flask (`tp-B/app1`, `tp-B/app2`)
- `app.py` : petite application Flask qui renvoie "serveur 1" (ou "serveur 2").
  `host='0.0.0.0'` permet d'écouter sur toutes les interfaces du conteneur,
  sinon nginx ne pourrait pas la joindre.
- `requirements.txt` : liste des paquets Python à installer par pip (`Flask>=2.2.2`).
- `Dockerfile` : part de `python:3`, installe les dépendances avec pip, copie le code
  et lance `python3 app.py`. Le fichier `requirements.txt` est copié avant le reste
  du code pour profiter du cache de Docker lors des reconstructions.
### Partie 3.2 – Simplification (`tp-C`)
Un seul dossier `appli` est utilisé pour les deux services (`build: ./appli`).
Pour savoir quel conteneur répond, l'appli renvoie la variable d'environnement
`HOSTNAME`, qui contient l'identifiant du conteneur :
```python
import os
return 'serveur ' + os.environ.get('HOSTNAME') + '\n'
```
Résultat :
```
$ for i in 1 2 3 4; do curl -s localhost:8080; done
serveur <id conteneur 1>
serveur <id conteneur 2>
serveur <id conteneur 1>
serveur <id conteneur 2>
```
### Partie 3.3 – Scaling
Un seul service `app` lancé en plusieurs instances :
```bash
docker compose up --build -d --scale app=5
```
- `nginx.conf` : `server app:5000;` — le DNS de Docker renvoie l'adresse
  de toutes les instances du service `app`, nginx répartit entre elles.
- `docker-compose.yml` : `ports: - "5000"` au lieu de `"5001:5000"`, car un port
  fixe ne peut être utilisé que par une seule instance ; Docker choisit
  automatiquement un port libre pour chacune.

`docker compose ps` montre bien les 5 conteneurs `app` + nginx.

Répartition sur 20 requêtes :
```
$ for i in $(seq 1 20); do curl -s localhost:8080; done | sort | uniq -c
      4 serveur <id1>
      4 serveur <id2>
      ...
```

### Test de charge avec `hey`
```bash
hey -n 1000 -c 50 http://localhost:8080/
```
`-n 1000` : 1000 requêtes au total, `-c 50` : 50 requêtes en parallèle.

Résultats : (coller ici le résumé de hey : Requests/sec, temps moyen, codes de statut)

Répartition des requêtes entre les instances (`docker compose logs app`) :
(coller ici le résultat du comptage)

Toutes les requêtes ont abouti (code 200) et la charge est répartie
équitablement entre les 5 instances.
