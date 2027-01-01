import pandas as pd
import matplotlib.pyplot as plt

# Charger les données
file_path = "C:\\Users\\clave\\Documents\\M1\\Projet\\code python\\mesures_can.csv"
df = pd.read_csv(file_path)

# Convertir le timestamp en secondes relatives
if not df.empty:
    df['timestamp'] = df['timestamp'] - df['timestamp'].min()

# --- CONFIGURATION DES COLONNES ---
# Assure-toi que ces noms correspondent EXACTEMENT à ceux définis dans ton DECODAGE_PROTOCOLE
col_tension_101 = "Tension_0x101"
col_puissance_101 = "Puissance_0x101"
col_courant_101 = "Courant_0x101"
col_couple_chaine_0D3 = "Couple_chaine_0x0D3"
col_couple_moteur_0D3 = "Couple_moteur_nominal_0x0D3"
col_puissance_moteur_0D4 = "Puissance_moteur_0x0D4"
col_couple_moteur_048 = "Couple_moteur_0x048"
col_couple_pedale_206 = "Couple_pedale_0x206"

# Vérification de la présence des colonnes
missing = [c for c in [col_tension_101, col_puissance_101, col_courant_101, col_couple_chaine_0D3, col_couple_moteur_0D3, col_puissance_moteur_0D4, col_couple_moteur_048, col_couple_pedale_206] if c not in df.columns]
if missing:
    print(f"❌ Colonnes manquantes dans le CSV : {missing}")
    print(f"Colonnes disponibles : {list(df.columns)}")
else:
    # Création d'une figure avec 3 graphiques superposés (3 lignes, 1 colonne)
    fig, (ax1, ax2, ax3) = plt.subplots(3, 1, figsize=(12, 10), sharex=True)

    # 1er Graphique : TENSION
    ax1.plot(df['timestamp'], df[col_tension_101], color='blue', linewidth=1.5)
    ax1.set_ylabel("Tension (V)")
    ax1.set_title("Analyse Télémétrie Vélo - ID 0x101")
    ax1.grid(True, alpha=0.3)

    # 2ème Graphique : PUISSANCE
    ax2.plot(df['timestamp'], df[col_puissance_101], color='red', linewidth=1.5)
    ax2.set_ylabel("Puissance (W)")
    ax2.grid(True, alpha=0.3)

    # 3ème Graphique : COURANT
    ax3.plot(df['timestamp'], df[col_courant_101], color='green', linewidth=1.5)
    ax3.set_ylabel("Courant (A)")
    ax3.set_xlabel("Temps (s)")
    ax3.grid(True, alpha=0.3)
    

    # 4ème Graphique : COUPLE CHAINE
    fig2, (ax4, ax5, ax6, ax7, ax8) = plt.subplots(5, 1, figsize=(12, 10), sharex=True)
    ax4.plot(df['timestamp'], df[col_couple_chaine_0D3], color='purple', linewidth=1.5)
    ax4.set_ylabel("Couple Chaine 0D3 (Nm)")
    ax4.grid(True, alpha=0.3)
    
    # 5ème Graphique : COUPLE MOTEUR
    ax5.plot(df['timestamp'], df[col_couple_moteur_0D3], color='orange', linewidth=1.5)
    ax5.set_ylabel("Couple Moteur 0D3 (Nm)")
    ax5.grid(True, alpha=0.3)

    # 6ème Graphique : PUISSANCE MOTEUR
    ax6.plot(df['timestamp'], df[col_puissance_moteur_0D4], color='brown', linewidth=1.5)
    ax6.set_ylabel("Puissance Moteur 0D4 (W)")
    ax6.grid(True, alpha=0.3)

    # 7ème Graphique : COUPLE MOTEUR 0x048
    ax7.plot(df['timestamp'], df[col_couple_moteur_048], color='cyan', linewidth=1.5)
    ax7.set_ylabel("Couple Moteur 0x048 (Nm)")
    ax7.grid(True, alpha=0.3)
    ax7.set_xlabel("Temps (s)")

    # 8ème Graphique : COUPLE PEDALE
    ax8.plot(df['timestamp'], df[col_couple_pedale_206], color='magenta', linewidth=1.5)
    ax8.set_ylabel("Couple Pédale 206 (Nm)")
    ax8.grid(True, alpha=0.3)
    ax8.set_xlabel("Temps (s)")

    # Ajustement automatique de l'espacement pour éviter que les titres se chevauchent
    plt.tight_layout()
    
    # Affichage
    plt.show()