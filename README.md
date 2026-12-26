# Ateliers ISCD

**Infrastructure et Services Cloud pour Data** · INPT · Master Data & AI · 2026–2027

Youssef Amazzal · Encadré par le Pr. Youssef GAHI

Ce dépôt regroupe les travaux pratiques du module. Chaque atelier contient son code, ses données de démonstration et un guide d’exécution autonome.

| Atelier | Sujet | Accès |
| --- | --- | --- |
| 01 | De machines vides à une plateforme data sur Kubernetes avec Terraform et Ansible | [Code et guide](./Atelier-01/) · [Architecture](./Atelier-01/docs/architecture.svg) |

## Démarrage

Cloner le dépôt une seule fois puis se placer dans le dossier de l’atelier choisi. Pour le premier atelier, ouvrir un terminal Ubuntu sous WSL2 avec Docker Desktop actif.

```bash
git clone https://github.com/youssefama/Ateliers-ISCD.git
cd Ateliers-ISCD/Atelier-01
```

Consulter les [prérequis et les commandes de déploiement](./Atelier-01/README.md) avant de lancer les scripts.

## Atelier 01 · Du CSV à la requête SQL

Sur un poste de 8 Go, Terraform crée un cluster Kind de trois nœuds. Ansible déploie les services et les traitements dans le namespace `data`. Spark transforme les 2 500 transactions fictives en Parquet sur HDFS. Trino interroge la table enregistrée dans Hive Metastore.

![Architecture de la plateforme de l’atelier 01](./Atelier-01/docs/architecture.svg)

Après reconstruction, les dix contrôles ont réussi. La dernière relance a conservé les 2 500 lignes sans modification Terraform ni Ansible.
