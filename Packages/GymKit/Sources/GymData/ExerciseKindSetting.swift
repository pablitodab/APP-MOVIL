import Foundation
import SwiftData
import GymCore

/// Tipo de un ejercicio del catálogo (`ExerciseKind`) cuando no es el de por defecto.
///
/// Va en un modelo aparte, enlazado por `ExerciseDefinition.id`, para no modificar
/// `ExerciseDefinition` (esquema V1 con datos). Un ejercicio sin fila aquí es de
/// repeticiones y peso: así todos los ejercicios ya creados siguen igual sin tocarlos.
@Model
public final class ExerciseKindSetting {
    @Attribute(.unique) public var definitionID: UUID
    /// `ExerciseKind.rawValue`. Se persiste: **no renombrar**.
    public var kindRaw: String

    public init(definitionID: UUID, kind: ExerciseKind) {
        self.definitionID = definitionID
        self.kindRaw = kind.rawValue
    }

    /// Tipo guardado; un valor desconocido cuenta como repeticiones y peso.
    public var kind: ExerciseKind {
        get { ExerciseKind(rawValue: kindRaw) ?? .weightReps }
        set { kindRaw = newValue.rawValue }
    }
}

public enum ExerciseKindError: Error, Equatable, LocalizedError {
    /// El ejercicio ya tiene series: cambiar el tipo cambiaría el significado de las guardadas.
    case hasLoggedSets

    public var errorDescription: String? {
        switch self {
        case .hasLoggedSets:
            return "Este ejercicio ya tiene series registradas, así que no se puede cambiar su tipo. Crea otro ejercicio con el tipo que quieras."
        }
    }
}

extension ExerciseKindSetting {
    /// Tipos de todos los ejercicios que no son de repeticiones y peso, por `ExerciseDefinition.id`.
    public static func byDefinition(_ rows: [ExerciseKindSetting]) -> [UUID: ExerciseKind] {
        var result: [UUID: ExerciseKind] = [:]
        for row in rows where row.kind != .weightReps {
            result[row.definitionID] = row.kind
        }
        return result
    }

    /// Todos los tipos guardados (una consulta), para recorrer muchos ejercicios.
    public static func all(in context: ModelContext) throws -> [UUID: ExerciseKind] {
        byDefinition(try context.fetch(FetchDescriptor<ExerciseKindSetting>()))
    }
}

extension ExerciseDefinition {
    private func kindRow(in context: ModelContext) throws -> ExerciseKindSetting? {
        let id = self.id
        var descriptor = FetchDescriptor<ExerciseKindSetting>(predicate: #Predicate { $0.definitionID == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Tipo del ejercicio; repeticiones y peso si no tiene otro.
    public func kind(in context: ModelContext) throws -> ExerciseKind {
        try kindRow(in: context)?.kind ?? .weightReps
    }

    /// Tipo del ejercicio leído de su propio contexto. Repeticiones y peso si no está
    /// guardado en ninguno o la consulta falla (es lo que eran todos antes de existir tipos).
    public var kind: ExerciseKind {
        guard let modelContext else { return .weightReps }
        return (try? kind(in: modelContext)) ?? .weightReps
    }

    /// `true` si alguna aparición del ejercicio tiene series hechas.
    public var hasLoggedSets: Bool {
        entries.contains { !$0.sets.isEmpty }
    }

    /// Cambia el tipo. Lanza `ExerciseKindError.hasLoggedSets` si ya hay series guardadas
    /// con otro tipo (cambiaría lo que significan); repetir el mismo tipo no falla.
    public func setKind(_ kind: ExerciseKind, in context: ModelContext) throws {
        let existing = try kindRow(in: context)
        let current = existing?.kind ?? .weightReps
        guard kind != current else { return }
        guard !hasLoggedSets else { throw ExerciseKindError.hasLoggedSets }
        if kind == .weightReps {
            if let existing { context.delete(existing) }
        } else if let existing {
            existing.kind = kind
        } else {
            context.insert(ExerciseKindSetting(definitionID: id, kind: kind))
        }
    }

    /// Crea un ejercicio nuevo con sus músculos y su tipo (ver `create(named:muscles:in:)`).
    public static func create(
        named name: String,
        muscles: [MuscleGroup],
        kind: ExerciseKind,
        in context: ModelContext
    ) throws -> ExerciseDefinition {
        let created = try create(named: name, muscles: muscles, in: context)
        try created.setKind(kind, in: context)
        return created
    }

    /// Borra la fila de tipo al quitar el ejercicio del catálogo (lo llama `deleteFromCatalog`).
    func deleteKindRow(in context: ModelContext) throws {
        if let row = try kindRow(in: context) {
            context.delete(row)
        }
    }
}
