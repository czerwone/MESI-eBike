//
//  credentials.swift
//  MESI eBike (Data Acq.)
//
//  NE PAS COMMITTER
//
//  Ce fichier contient des informations sensibles (URL de base de données et token d'authentification) nécessaires au fonctionnement de l'application. Il est exclu du contrôle de version Git.
//
//  Created by Ghislain on 13/05/2026.
//

// Secrets.swift — NE PAS commITTER
import Foundation

final class Credentials {
    static let shared = Credentials()

    let tursoURL = "libsql://ebikemesi1-czerwone.aws-eu-west-1.turso.io"
    let tursoAuthToken = "eyJhbGciOiJFZERTQSIsInR5cCI6IkpXVCJ9.eyJhIjoicnciLCJpYXQiOjE3Nzg2NTgyNjMsImlkIjoiMDE5ZGYyMTAtNWIwMS03MmE1LThjYjktM2M5MzM5MmE5YTNhIiwicmlkIjoiMzlmYjE0ZDQtOWMwYS00NjQ4LWEwMDAtNmYyZjUwOWE0OTQyIn0.Erg34wBmqXjKra3k3xtf2s8nckxM4tK9h45DL8JJZOFiSKjITBoDZgtBLHalKrngh0LYayE25bSf79zdhvyOBQ"
    private init() {}
}

