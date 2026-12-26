# Plateforme data sur Kubernetes avec Terraform et Ansible

**Atelier 1 · Infrastructure et Services Cloud pour Data · INPT · Master Data & AI · 2026–2027**
Youssef Amazzal · Encadrant Pr. Youssef GAHI

Cet atelier déploie un cluster Kind local et transforme **2 500 transactions bancaires fictives** en une table Parquet interrogeable avec Trino. Le script `plateforme.sh` orchestre le provisionnement, le déploiement et dix contrôles fonctionnels.

![Architecture du cluster iscd, des volumes et des flux de données](docs/architecture.svg)

[Schéma PNG haute résolution](docs/architecture.png)

Terraform crée trois conteneurs Docker et génère le kubeconfig et l’inventaire. Le groupe `cluster` est vide. Les trois plays prévus pour les VM sont ignorés. Le dernier play s’exécute sur localhost, attend trois nœuds prêts et applique les manifestes dans `data`.

1. La ConfigMap `transactions-csv` alimente le Job `hdfs-chargement`, qui écrit `/raw/transactions.csv` sur HDFS.
2. Le driver Spark lance deux exécuteurs, ajoute la colonne `jour` et écrit dans `/warehouse/banque.db/transactions` avec une réplication de 2.
3. Hive Metastore enregistre le schéma et l’emplacement dans PostgreSQL. Le coordinateur Trino consulte ce catalogue et distribue la lecture des fichiers au worker.

## Préparer Windows et Ubuntu

- Prévoir 8 Go de RAM sur le poste et 20 Go libres. L’annexe B recommande de rendre au moins 6 Go de mémoire et 15 Go de disque accessibles à Docker. Fermer les applications lourdes.
- Installer Ubuntu sous WSL2, lancer Docker Desktop avec le moteur WSL2 et activer l’intégration de la distribution Ubuntu. Utiliser les conteneurs Linux.
- Prévoir Bash, Git, sudo, curl, tar, GnuPG, lsb_release, les certificats CA et un accès Internet aux registres, à Ansible Galaxy et à Maven Central.
- Cloner dans le système de fichiers Linux de préférence. Sous OneDrive, vérifier les droits du dossier et limiter l’accès aux fichiers locaux sensibles. Git ignore ces fichiers mais ne bloque pas leur synchronisation par OneDrive.

Depuis le dossier `Atelier-01/` du dépôt dans **Ubuntu**, définir ces variables dans chaque nouveau terminal. Le script choisit Multipass par défaut et cet atelier fournit uniquement le module Kind. Utiliser un répertoire de confiance avant de définir `ANSIBLE_CONFIG`.

```bash
export PATH="$HOME/.local/bin:$PATH"
export VARIANTE=kind
export KUBECONFIG="$PWD/kubeconfig"
export ANSIBLE_CONFIG="$PWD/ansible/ansible.cfg"
docker info
git ls-files --stage -- '*.sh'
VARIANTE=kind ./plateforme.sh outils
```

Les trois scripts doivent avoir le mode Git `100755`. Si le montage Windows perd ce droit, utiliser `chmod +x plateforme.sh verifier.sh outils/installer_outils.sh` ou refaire le clone sous Linux. Les scripts utilisent des fins de ligne LF.

### Versions de référence

| Couche | Versions constatées ou déclarées |
|---|---|
| Exécutables observés sous WSL amd64 | Terraform 1.15.6, Ansible Core 2.16.19, kubectl 1.36.1, Helm 4.3.3, Kind 0.31.0 |
| Providers verrouillés | tehcyx/kind 0.13.0, hashicorp/local 2.9.1 |
| Kubernetes et collection | kindest/node:v1.36.4, ansible.posix 2.2.2 |
| Stockage et catalogue | postgres:16.10, apache/hive:4.1.0 pour HDFS et Hive, curlimages/curl:8.20.0, JDBC PostgreSQL 42.7.8 |
| Traitement et SQL | apache/spark:4.1.0-java21-python3, trinodb/trino:478 |

Le script installe les outils absents. Terraform doit être en version 1.9 ou supérieure et Ansible Core en 2.16 ou supérieure. Vérifier les versions affichées car apt peut évoluer. Le script cible kubectl 1.36.8 lors d’une installation neuve et conserve les binaires déjà disponibles. Helm est vérifié mais aucun chart n’est utilisé.

## Déployer

Vérifier que le nom `iscd` est libre pour une installation neuve. En cas de cluster existant, vérifier que le state local lui correspond avant de poursuivre. Ne pas utiliser un deuxième clone pour administrer le même cluster.

```bash
kind get clusters
terraform -chdir=terraform/kind init
terraform -chdir=terraform/kind validate
terraform -chdir=terraform/kind plan
```

Sur un poste vierge, le plan doit ajouter `kind_cluster.atelier` et `local_file.inventaire`. **Arrêter en cas de destruction inattendue.** La commande suivante relance init puis applique automatiquement le plan recalculé. Elle installe la collection, lance le playbook et appelle le vérificateur.

```bash
VARIANTE=kind ./plateforme.sh up
```

Suivre le déploiement dans un second terminal après création du kubeconfig avec `kubectl -n data get pods -w`. Les premières images peuvent prendre plusieurs minutes. Le rôle attend les nœuds Ready pendant 300 s et chaque composant pendant 1 800 s au maximum après son application.

## Vérifier les résultats

```bash
kubectl config current-context
kubectl get nodes -o wide
kubectl -n data get pods,svc,pvc,jobs -o wide
kubectl -n data exec deploy/trino-coordinator -- getent hosts hdfs-namenode hive-metastore postgres
kubectl -n data exec hdfs-namenode-0 -- hdfs dfs -ls -R /raw /warehouse
kubectl -n data logs job/spark-transactions -c driver | grep -E 'Lignes|Hive client'
VARIANTE=kind ./plateforme.sh verifier
```

Le contexte attendu est `kind-iscd`. Le vérificateur renvoie 1 si un contrôle échoue. Pour examiner directement les résultats avec un client Java limité en mémoire, définir cette fonction dans le terminal courant.

```bash
requete_atelier() {
  kubectl -n data exec deploy/trino-coordinator -- \
    env JAVA_TOOL_OPTIONS="-Xms32m -Xmx128m" \
    trino --output-format=ALIGNED --execute "$1"
}
requete_atelier "SELECT node_id, coordinator, state FROM system.runtime.nodes"
requete_atelier "SELECT count(*) FROM hive.banque.transactions"
requete_atelier "SELECT type_operation, count(*) AS nb, round(sum(montant)) AS total_mad, sum(est_fraude) AS fraudes FROM hive.banque.transactions GROUP BY type_operation ORDER BY nb DESC"
```

| Opération | Lignes | Total arrondi en MAD | Fraudes |
|---|---:|---:|---:|
| paiement_carte | 1 400 | 733 614 | 28 |
| retrait | 503 | 235 576 | 9 |
| virement | 427 | 237 481 | 9 |
| prelevement | 170 | 89 682 | 3 |

### Interfaces locales

Dans deux terminaux distincts, avec les variables exportées, lancer une commande par terminal. Fermer chaque tunnel avec Ctrl+C.

```bash
kubectl -n data port-forward svc/hdfs-namenode 9870:9870
kubectl -n data port-forward svc/trino 8080:8080
```

- [NameNode](http://localhost:9870) affiche les DataNodes. Dans **Utilities → Browse the file system**, ouvrir `/warehouse/banque.db/transactions`.
- [Trino](http://localhost:8080) permet de consulter les workers et les requêtes. Saisir un nom d’utilisateur puis activer **Finished**.

## Modifier la capacité

Dans `ansible/group_vars/all.yml`, passer d’abord `hdfs_datanodes` de 2 à 3 puis, si les ressources le permettent, `trino_workers` de 1 à 2. Après **chaque** changement, exécuter les contrôles suivants. Les manifestes contiennent du Jinja2 et doivent être rendus par Ansible.

```bash
(cd ansible && ansible-playbook site.yml)
kubectl -n data get pods -o wide
kubectl -n data exec hdfs-namenode-0 -- hdfs dfsadmin -report -live
kubectl describe nodes | grep -E '^Name:|^  memory  '
requete_atelier "SELECT node_id, coordinator, state FROM system.runtime.nodes"
```

À trois DataNodes, deux pods partagent un worker. Le facteur de réplication reste 2. Avec deux workers Trino, le moteur rapporte trois nœuds actifs, coordinateur compris. Rétablir 2 DataNodes et 1 worker Trino puis relancer le playbook avant les tests de panne. Le PVC du troisième DataNode peut rester lié.

**Étape 6.3 limitée au plan**, sur le cluster initial déjà géré par Terraform.

```bash
terraform -chdir=terraform/kind plan -var="nb_workers=3"
```

Le plan relevé avec le provider 0.13.0 indiquait `2 to add, 0 to change, 2 to destroy`. Le cluster entier et l’inventaire auraient été remplacés. Aucun troisième worker Kubernetes n’a été créé. Ne pas appliquer ce changement pour conserver les volumes locaux.

## Expériences de panne sur un cluster de test

Ces essais interrompent le service. Vérifier le contexte `kind-iscd`, la disponibilité des données sources et le placement actuel. Surveiller les pods dans un autre terminal avec `kubectl -n data get pods -o wide -w`. Attendre le retour à la normale entre les essais.

1. **Deployment Trino**. Relever le nom du worker avec `kubectl -n data get pods -l app=trino,role=worker -o wide`. Remplacer NOM_DU_POD dans `kubectl -n data delete pod NOM_DU_POD --wait=false`. Observer le nouveau nom et la nouvelle IP.
2. **StatefulSet HDFS**. Comparer `kubectl -n data get pods,pvc -l app=hdfs-datanode -o wide` avant et après `kubectl -n data delete pod hdfs-datanode-0 --wait=false`. L’ordinal et le volume sont conservés.
3. **Nœud Docker**. Relever les pods de `iscd-worker2` avec `kubectl -n data get pods -o wide --field-selector=spec.nodeName=iscd-worker2`. Arrêter le nœud avec `docker stop iscd-worker2`, observer `kubectl get nodes` et les pods, puis lancer le vérificateur. Rétablir le nœud avec `docker start iscd-worker2`, attendre son retour avec `kubectl wait --for=condition=Ready node/iscd-worker2 --timeout=300s`, vérifier les pods puis relancer `VARIANTE=kind ./plateforme.sh verifier`.

Lors de l’atelier, le worker Trino a été recréé sur `iscd-worker`. Le NameNode et le DataNode 1 ont attendu le retour de `iscd-worker2`. Les 2 500 lignes étaient ensuite accessibles. Le placement peut changer à chaque reconstruction. Les trois conteneurs partagent un seul hôte et le NameNode est unique.

## Reconstruire et tester l’idempotence

**Destruction volontaire uniquement**. La commande `down` lance Terraform avec approbation automatique et supprime l’accès local. Les volumes du cluster sont perdus. Sauvegarder toute donnée non reproductible avant cette opération. Conserver les valeurs initiales et le CSV.

```bash
cp ansible/inventaire.ini inventaire-avant.ini
mkdir -p journaux
kubectl get nodes -o wide > journaux/nodes-avant.txt
VARIANTE=kind ./plateforme.sh down
kind get clusters
VARIANTE=kind ./plateforme.sh up
kubectl get nodes -o wide > journaux/nodes-apres.txt
diff inventaire-avant.ini ansible/inventaire.ini
diff journaux/nodes-avant.txt journaux/nodes-apres.txt
```

L’inventaire reste identique car il ne stocke que le nombre de nœuds. Les IP internes ont été réattribuées. Après vérification du plan, relancer `VARIANTE=kind ./plateforme.sh up` sans modifier les variables. Dernier résultat observé après reprise de Spark et relance à configuration constante, avec les dix contrôles réussis.

| Terraform | Ansible | Chaîne data |
|---|---|---|
| 0 added, 0 changed, 0 destroyed | ok=27, changed=0, unreachable=0, failed=0 | 3 nœuds prêts, 2 DataNodes, 1 worker Trino, 2 500 lignes |

## Diagnostic

| Symptôme | Vérification et action |
|---|---|
| Configuration Ansible ignorée sous /mnt/c | Refaire les exports depuis la racine puis vérifier `ansible --version`. Les groupes de VM vides sont attendus avec Kind. |
| CLI Trino terminé avec 137 | Utiliser la fonction ci-dessus et consulter les événements. Le code seul ne confirme pas un OOMKilled. Le script de vérification masque certaines erreurs du client. |
| Attente Spark expirée | Consulter `kubectl -n data describe job spark-transactions`, les logs du driver et `kubectl -n data get events --sort-by=.metadata.creationTimestamp`. Lors de la reconstruction, le traitement a duré environ 19 min, téléchargements compris. Le rôle utilise désormais 1 800 s au lieu de 900 s. Si le Job a abouti, reprendre le playbook puis vérifier la chaîne. |
| CSV modifié mais table inchangée | Un Job Complete ne se relance pas automatiquement. Actualiser la ConfigMap puis recréer les Jobs de chargement et de transformation dans cet ordre. Spark réécrit la table. |
| Pod Pending | Lire `kubectl -n data describe pod NOM_DU_POD`, contrôler les réservations mémoire, les PVC et le nœud portant le volume. |

## Fichiers de l’atelier

```text
├── plateforme.sh                 # outils, up, verifier, down
├── verifier.sh                   # contrôles de bout en bout
├── outils/installer_outils.sh
├── donnees/transactions.csv
├── terraform/kind/               # main, variables, versions, outputs et verrou
├── ansible/
│   ├── ansible.cfg, site.yml, requirements.yml
│   ├── group_vars/all.yml
│   └── roles/                    # commun, k3s_serveur, k3s_agent,
│                                 # cluster_pret et plateforme_data
├── kubernetes/                   # huit manifestes multi-objets
├── docs/                         # architecture.svg et architecture.png
├── .gitattributes
├── .gitignore
└── README.md
```

Les accès, états et plans Terraform, inventaires générés, journaux, caches et documents de travail restent locaux. Le verrou des providers est versionné. Le rôle crée le Secret PostgreSQL à la demande. Ce laboratoire désactive les permissions HDFS et utilise des services internes sans configuration de production. Ne pas exposer les interfaces sur le réseau public.
