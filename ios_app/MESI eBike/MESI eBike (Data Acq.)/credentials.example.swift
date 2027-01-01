//
//  credentials.example.swift
//  MESI eBike (Data Acq.)
//
//  Fichier d'exemple — Copier ce fichier sous le nom `credentials.swift`
//  et renseigner vos propres identifiants Turso Cloud.
//
//  Le fichier `credentials.swift` est dans le .gitignore et ne doit
//  JAMAIS être commité car il contient des secrets.
//

import Foundation

final class Credentials {
    static let shared = Credentials()

    // URL de votre base de données Turso (format: libsql://<db-name>-<org>.turso.io)
    let tursoURL = "libsql://votre-base-votre-org.turso.io"

    // Token d'authentification Turso (généré via `turso db tokens create <db-name>`)
    let tursoAuthToken = "votre-token-d-authentification"

    private init() {}
}
