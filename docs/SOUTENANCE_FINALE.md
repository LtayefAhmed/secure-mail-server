# 🎓 GUIDE DE SOUTENANCE : SERVEUR DE MESSAGERIE SÉCURISÉ (MFA)

Ce document est ton fil rouge pour le jour de la soutenance. Il détaille exactement ce que tu dois dire et montrer à l'écran, étape par étape, avec les explications techniques pour impressionner le jury.

---

## 🛠️ ÉTAPE 0 : PRÉPARATION AVANT LA DÉMO (HORS-JURY)
*Fais ceci 15 minutes avant le début de ta défense :*

1. **Vérifie ton fichier hosts Windows** (celui qui simule un nom de domaine) :
   - Fichier : `C:\Windows\System32\drivers\etc\hosts`
   - Contient : `192.168.1.100  mail.local` (ajuste l'IP si la VM a changé).
2. **Démarre la VM Rocky Linux 10** et vérifie que tout tourne :
   - `bash /root/quick_check.sh` sur la VM -> Tous les services doivent être 'active' et les ports 'LISTENING'.
3. **Prépare tes téléphones/applications** : ouvre Google Authenticator avec les deux profils prêts (le profil "Roundcube" et le profil "SSH").
4. **Ouvre 3 fenêtres sur ton PC** :
   - PowerShell (pour SSH).
   - Navigateur privé (sur `https://mail.local/roundcubemail`).
   - Thunderbird (ouvert avec le compte `mailuser`).

---

## 🚀 ÉTAPE 1 : INTRODUCTION
**Ce que tu dis :**
> "Bonjour, je vous présente mon projet de Serveur de Messagerie Sécurisé déployé de façon automatisée sur Rocky Linux 10. Le cahier des charges exige une architecture de production moderne intégrant Postfix (SMTP), Dovecot (IMAP), et Roundcube (Webmail). La pièce maîtresse de ce projet est l'intégration d'un **Mécanisme d'Authentification Forte (MFA)** à la fois sur l'interface d'administration Linux (SSH) et sur l'interface utilisateur web."

---

## 🌐 ÉTAPE 2 : DÉMONSTRATION DU WEBMAIL & 2FA (3 Minutes)
*(Ouvre ton navigateur sur Roundcube)*

**Ce que tu fais et dis :**
1. **Montre l'URL HTTPS :**
   > "Comme vous pouvez le voir, l'accès se fait via un nom de domaine local (`mail.local`) intercepté par mon fichier hosts, et la connexion est sécurisée en HTTPS via des certificats SSL."
2. **Connecte-toi :** `mailuser` / `SecureMail@2026`.
3. **Le Prompt MFA apparaît :**
   > "Suite à mon paramétrage, le portail web exige un code TOTP généré sur mon smartphone."
   *Entre le code Roundcube !*
4. **Envoie d'un E-mail :**
   - Compose un email et envoie-le à `testuser@mail.local`.
   > "Le mail vient d'être soumis à Postfix qui s'est occupé de l'acheminement de manière instantanée."

---

## 📧 ÉTAPE 3 : DÉMONSTRATION DU CLIENT LOURD (THUNDERBIRD) (2 Minutes)
*(Ouvre Thunderbird)*

**Ce que tu fais et dis :**
1. **Montre la boîte de réception ("Inbox") :**
   > "Ici via Thunderbird, nous récupérons les emails via le protocole IMAPS sur le port 993, entièrement chiffré par TLS."
2. **Anticipe la question piège classique : "Pourquoi n'a-t-il pas demandé de MFA ici ?"**
   > "Certains pourraient se demander pourquoi Thunderbird n'a pas demandé de code MFA. C'est classique et volontaire. Les protocoles IMAP et SMTP ne prennent en charge nativement que l'authentification simple par nom d'utilisateur et mot de passe. C'est pourquoi j'ai concentré le filtre MFA interactif sur les point d'entrées réels (Le Portail Web et l'accès SSH complet), laissant la sécurité de Thunderbird basée sur du TLS chiffré robuste, comme prévu dans l'architecture."

---

## 🛡️ ÉTAPE 4 : LE CŒUR DE LA SÉCURITÉ : SSH AVEC MFA (3 Minutes)
*(Ouvre PowerShell et mets-le en plein écran)*

**Ce que tu fais et dis :**
1. **Lance la connexion :** `ssh mailuser@192.168.1.100` (ou `mail.local`).
2. **Le système demande le Mot de passe PUIS le Code :**
   > "Et voici la protection MFA ancrée directement dans l'infrastructure Linux via les modules système PAM (Pluggable Authentication Modules). Pour accéder au serveur, j'ai configuré la fonction 'keyboard-interactive' qui oblige le serveur SSH à bloquer l'accès en demandant deux prompts séparés : le mot de passe, puis le token local Google Authenticator."
   *Tape `SecureMail@2026` puis ton code SSH.*
3. **Connexion réussie :** Le mot de bienvenue "SECURE MAIL SERVER" s'affiche de manière magnifique !
   > "Nous voici connectés de manière totalement sécurisée à bas niveau."

---

## ⚙️ ÉTAPE 5 : SOUS LE CAPOT (2 Minutes)
*(Maintenant connecté en SSH dans PowerShell, passe en root)*

**Montre au jury comment tu as protégé le serveur en arrière-plan :**

1. **Fail2Ban (Anti-Bruteforce) :**
   - Tape : `fail2ban-client status sshd`
   > "Le serveur est protégé contre les attaques de force brute. Après 3 échecs, Fail2Ban met l'adresse IP en quarantaine de façon automatisée."
2. **SELinux (Sécurité stricte) :**
   - Tape : `getenforce` (Il doit afficher `Enforcing`).
   > "C'est l'un des points forts de mon projet : le serveur tourne au maximum de sa sécurité avec SELinux activé. J'ai configuré les contextes précis comme `ssh_home_t` pour que les fichiers secrets MFA (TOTP) puissent être manipulés sans que des processus tiers n'y accèdent."
3. **Ports Restreints :**
   - Tape : `ss -tlnp | grep -E ':22|:25|:143|:443|:465|:587|:993|:995'`
   > "Sur le pare-feu, seuls les stricts ports vitaux de communication sont ouverts : 443 pour le Web, 22 pour SSH, et le bloc IMAP/SMTP standard, tout le reste est rejeté par Firewalld."

---

## 🎉 CONCLUSION
**Ce que tu dis pour clôturer :**
> "En conclusion, j'ai déployé un environnement de messagerie complet (Postfix/Dovecot/Roundcube/MariaDB), de qualité production, hautement cloisonné sous Rocky Linux 10, et dont les accès humains clés requièrent une preuve cryptographique MFA (Google Authenticator). Je suis à votre disposition pour vos questions."
