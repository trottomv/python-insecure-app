## Objectifs pédagogiques
 
* Comprendre les principes du **Software Composition Analysis (SCA)** et de la **Supply Chain Security** (dépendances directes vs transitives).
* Déployer un workflow GitHub Actions dédié à Trivy (`.github/workflows/trivy.yml`) selon l'architecture **un fichier de workflow par scanner**.
* Utiliser le projet de référence FastAPI vulnérable [python-insecure-app](GitHub - trottomv/python-insecure-app: This project is a deliberately vulnerable FastAPI application…) pour auditer les dépendances open source (`requirements/common.in` et `pyproject.toml`).
* Mettre en place une **Quality Gate bloquante** basée sur la sévérité (`HIGH,CRITICAL`) et le statut de correction (`--ignore-unfixed`).
* Maîtriser le traitement des **not exploitable**, des vulnérabilités non atteignables (*Reachability Analysis*) et des exceptions documentées via le fichier de gouvernance `.trivyignore`.
* Exporter les vulnérabilités au format **SARIF** pour enrichir le tableau de bord de sécurité natif de GitHub (**Security > Dependabot / Code scanning**).
 
---
 
## Étape 1 : Architecture modulaire des workflows CI/CD
 
Dans la continuité des TPs précédents, nous maintenons l'architecture d'entreprise avec un workflow dédié et autonome pour le SCA :
 
```text
.github/
└── workflows/
    ├── gitleaks.yml     # Scan de secrets statique (Partie 2)
    ├── trufflehog.yml   # Scan & vérification dynamique de secrets (Partie 4)
    ├── semgrep.yml      # Analyse statique SAST du code source (Partie 6)
    └── trivy.yml        # Audit de sécurité des dépendances SCA (Partie 7)
```
 
---
 
## Étape 2 : Forker et cloner le projet `python-insecure-app`
 
Le projet utilisé pour ce TP est l'application vulnérable FastAPI :
👉 [GitHub - trottomv/python-insecure-app: This project is a deliberately vulnerable FastAPI application…](GitHub - trottomv/python-insecure-app: This project is a deliberately vulnerable FastAPI application…)
 
1. Rendez-vous sur la page GitHub du projet et cliquez sur le bouton **Fork** en haut à droite pour créer votre propre copie sous votre compte GitHub.
2. Clonez votre fork sur votre machine locale :
```bash
git clone https://github.com/VOTRE_PSEUDO/python-insecure-app.git
cd python-insecure-app
```
 
3. Observez le fichier `requirements/common.in` :
```text
-r base.in
fastapi[standard]~=0.115.0
jinja2~=3.0.0
requests~=2.34.0
```
> **Constat AppSec :** La dépendance `jinja2~=3.0.0` date d'une version vulnérable exposée à des failles de sécurité connues (notamment des risques de Server-Side Template Injection - SSTI et XSS selon le contexte d'utilisation).
 
---
 
## Étape 3 : Créer le workflow dédié `.github/workflows/trivy.yml`
 
1. Créez l'arborescence `.github/workflows/` si elle n'existe pas :
```bash
mkdir -p .github/workflows
```
 
2. Créez le fichier `.github/workflows/trivy.yml` avec la configuration suivante :
 
```yaml
name: DevSecOps - Trivy SCA Dependency Scan
 
on:
  push:
    branches: ["main"]
  pull_request:
    branches: ["main"]
 
permissions:
  contents: read
  security-events: write # Permet d'importer les alertes SARIF dans GitHub Security
 
jobs:
  trivy-sca:
    name: Trivy SCA Quality Gate
    runs-on: ubuntu-latest
 
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4
 
      - name: Run Trivy Vulnerability Scanner in FS (Filesystem) mode
        uses: aquasecurity/trivy-action@master
        with:
          scan-type: "fs"
          scan-ref: "."
          format: "sarif"
          output: "trivy-results.sarif"
          severity: "HIGH,CRITICAL"
          exit-code: "1" # Code de sortie 1 = fait échouer le job si une faille HIGH/CRITICAL est détectée
          ignore-unfixed: true # Ne bloque pas s'il n'existe aucun correctif officiel (évite de paralyser les équipes sans solution)
 
      - name: Upload Trivy SARIF report to GitHub Security
        uses: github/codeql-action/upload-sarif@v3
        if: always() # Publie le rapport même si Trivy a échoué
        with:
          sarif_file: "trivy-results.sarif"
```
 
### Points clés de cette configuration industrielle :
* `scan-type: "fs"` : Mode *Filesystem* (SCA). Analyse le code source, les manifests de dépendances (`requirements.txt`, `pyproject.toml`, `Pipfile.lock`, etc.) sans avoir besoin de construire une image Docker.
* `severity: "HIGH,CRITICAL"` : Évite d'inonder les développeurs avec des alertes mineures et concentre la Quality Gate sur le risque réel (SLA strict).
* `exit-code: "1"` : Condition bloquante. Dès qu'une CVE de niveau critique ou élevé est trouvée, le pipeline devient **rouge** (❌) et interdit le merge.
* `ignore-unfixed: true` : Règle d'or en entreprise. Si les mainteneurs d'un paquet n'ont pas encore publié de version corrigée, l'équipe Dev ne peut pas mettre à jour le package immédiatement ; on évite ainsi de bloquer la livraison pour une dette non actionnable directement.
 
Commitez et poussez le workflow sur votre branche principale :
 
```bash
git add .github/workflows/trivy.yml
git commit -m "ci: add dedicated trivy sca workflow"
git push origin main
```
 
---
 
## Étape 4 : Tester la détection et observer le blocage sur une Pull Request
 
1. Créez une nouvelle branche :
```bash
git checkout -b test/sca-vulnerabilities
```
 
2. Pour observer l'analyse de dépendances et simuler l'ajout d'une bibliothèque legacy non sécurisée, ajoutez un fichier `requirements.txt` à la racine contenant une version expressément vulnérable (ex: ancienne version de `urllib3` ou `certifi`) :
```bash
cat <<EOF > requirements.txt
fastapi==0.115.0
jinja2==3.0.0
urllib3==1.26.5
EOF
```
 
3. Commitez et poussez la branche :
```bash
git add requirements.txt
git commit -m "feat: add root requirements manifest with legacy dependencies"
git push origin test/sca-vulnerabilities
```
 
4. Ouvrez une **Pull Request** de `test/sca-vulnerabilities` vers `main`.
5. Observez l'encart des checks en bas de la PR :
* Le check **Trivy SCA Quality Gate** passe au **rouge** (❌).
* Cliquez sur **Details** : Trivy dresse un tableau avec l'ID de la CVE (ex: `CVE-2021-33503`, `CVE-2023-45803`), la sévérité, la version installée et la version corrigée (*Fixed Version*).
 
---
 
## Étape 5 : Requalification, Faux Positifs et Remédiation avec `.trivyignore`
 
En DevSecOps, face à une alerte SCA, trois voies s'offrent à l'ingénieur de sécurité :
1. **La mise à jour (Remédiation prioritaire) :** Mettre à jour la dépendance vers la version corrigée.
2. **L'analyse d'atteignabilité (*Reachability Analysis*) :** Si la fonction vulnérable de la bibliothèque n'est jamais importée ni appelée par l'application, l'exploitabilité réelle est nulle.
3. **L'exception formelle via `.trivyignore` :** Si la mise à jour introduit un *breaking change* majeur incompatible avec le planning de release ou s'il s'agit d'un faux positif / d'une bibliothèque réservée au dev local.
 
### Cas 1 : Résolution par mise à jour de version (Jinja2 & Urllib3)
Mettez à jour les paquets vers leurs versions sécurisées dans `requirements.txt` :
```text
fastapi==0.115.0
jinja2>=3.1.4
urllib3>=2.2.2
```
 
### Cas 2 : Traitement d'un faux positif / exception documentée avec `.trivyignore`
Le projet `python-insecure-app` dispose déjà d'un fichier `.trivyignore` à la racine. Ouvrez-le et documentez une exclusion selon la norme DevSecOps d'entreprise (CVE + Date d'expiration + Justification technique argumentée) :
 
```text
# .trivyignore
# Format attendu : ID de CVE avec justification obligatoire
 
# CVE-2021-33503 : ReDOS dans urllib3
# Justification AppSec : L'URL parsing vulnérable n'est invoqué que sur des endpoints de diagnostic internes sans exposition directe à Internet (Reachability nulle).
# Date d'expiration de l'exception : 2026-12-31
# Revue par : Security Champion ESIEA
CVE-2021-33503
```
 
Mettez à jour le dépôt avec ces correctifs :
 
```bash
git add requirements.txt .trivyignore
git commit -m "fix: upgrade vulnerable dependencies and document non-reachable CVE exception"
git push origin test/sca-vulnerabilities
```
 
Retournez sur la Pull Request : GitHub Actions relance le scan Trivy et le job repasse au **vert** (✅).
 
---
 
### Questions d'analyse :
 
1. **Dépendances directes vs transitives :** Quelle est la différence entre une dépendance directe (déclarée dans `requirements/common.in` ou `requirements.txt`) et une dépendance transitive ? Pourquoi les failles les plus critiques (ex: Log4Shell) se nichent-elles souvent dans les dépendances transitives ?
2. **Politique d'entreprise (`ignore-unfixed`) :** Pourquoi est-il recommandé d'activer `--ignore-unfixed` dans un pipeline CI bloquant de production, alors qu'un tableau de bord de management des risques hebdomadaire doit lui afficher la totalité des CVEs ?
3. **Reachability Analysis & Éloquence AppSec :** Expliquez la notion de *Reachability Analysis* (analyse d'atteignabilité). Si une CVE critique est présente dans une dépendance importée mais que le composant vulnérable n'est jamais exécuté par l'application, pourquoi est-il légitime de requalifier la sévérité opérationnelle (ex: de P0 à P3) ?
 
---
 
### Livrable attendu
 
* Le lien de votre fork GitHub du projet `python-insecure-app`.
* Une capture d'écran de l'onglet **Actions** montrant l'échec initial de Trivy (❌) avec la liste des CVEs détectées.
* Une capture d'écran de la Pull Request repassée au **vert** (✅) après remédiation et mise à jour de `.trivyignore`.
* Les réponses rédigées aux 3 questions d'analyse.