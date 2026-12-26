#!/usr/bin/env bash
# Contrôle toute la chaîne et affiche un bilan, étape par étape.
cd "$(dirname "$0")"
export KUBECONFIG="$PWD/kubeconfig"
K="kubectl -n data"
ECHECS=0
 
# controle "libellé" "valeur obtenue" "valeur attendue"
controle() {
  if [ "$2" = "$3" ]; then
    printf "  [ OK  ]  %-14s %s\n" "$2" "$1"
  else
    printf "  [ECHEC]  %-14s %s (attendu : %s)\n" "$2" "$1" "$3"
    ECHECS=$((ECHECS + 1))
  fi
}
trino() { $K exec deploy/trino-coordinator -- trino --output-format=TSV --execute "$1" 2>/dev/null; }
hdfs()  { $K exec hdfs-namenode-0 -- hdfs "$@" 2>/dev/null; }

echo "Bilan de la plateforme data"
echo "1. Cluster Kubernetes"
TOTAL=$(kubectl get nodes --no-headers 2>/dev/null | wc -l | tr -d ' ')
PRETS=$(kubectl get nodes --no-headers 2>/dev/null | awk '$2=="Ready"' | wc -l | tr -d ' ')
controle "Nœuds prêts" "$PRETS" "$TOTAL"
 
echo "2. PostgreSQL et Hive Metastore"
controle "PostgreSQL accepte les connexions" \
  "$($K exec postgres-0 -- pg_isready -q -U hive -d metastore && echo oui)" "oui"
controle "Trino joint hive-metastore:9083 par son nom" \
  "$($K exec deploy/trino-coordinator -- bash -c 'echo > /dev/tcp/hive-metastore/9083' 2>/dev/null && echo oui)" "oui"
 
echo "3. HDFS"
ATTENDUS=$($K get statefulset hdfs-datanode -o jsonpath='{.spec.replicas}')
VIVANTS=$(hdfs dfsadmin -report -live | grep -c '^Name:')
controle "DataNodes vivants" "$VIVANTS" "$ATTENDUS"
controle "CSV présent dans /raw" "$(hdfs dfs -test -e /raw/transactions.csv && echo oui)" "oui"
 
echo "4. Spark"
controle "Job spark-transactions terminé" \
  "$($K get job spark-transactions -o jsonpath='{.status.succeeded}')" "1"
PARQUET=$(hdfs dfs -ls -R /warehouse/banque.db/transactions | grep -c '\.parquet$')
controle "Fichiers Parquet écrits sur HDFS" "$([ "$PARQUET" -gt 0 ] && echo oui)" "oui"
 
echo "5. Trino"
ATTENDUS=$($K get deployment trino-worker -o jsonpath='{.spec.replicas}')
controle "Workers Trino actifs" \
  "$(trino "SELECT count(*) FROM system.runtime.nodes WHERE NOT coordinator AND state = 'active'")" "$ATTENDUS"
controle "Table banque.transactions dans le metastore" \
  "$(trino "SHOW TABLES FROM hive.banque LIKE 'transactions'")" "transactions"
LIGNES_CSV=$(($(wc -l < donnees/transactions.csv) - 1))
controle "Lignes lues par Trino = lignes du CSV" \
  "$(trino "SELECT count(*) FROM hive.banque.transactions")" "$LIGNES_CSV"
 
echo
if [ "$ECHECS" -eq 0 ]; then echo "RÉSULTAT : RÉUSSITE, toute la chaîne fonctionne."
else echo "RÉSULTAT : ÉCHEC, $ECHECS contrôle(s) en erreur."; exit 1; fi