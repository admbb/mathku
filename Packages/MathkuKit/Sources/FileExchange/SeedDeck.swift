import Foundation
import Model

/// Only reads the bundled, contract-tested sample. Never accepts external archives.
public enum SeedDeck {
    public static func load() throws -> ReviewCatalog {
        guard let url = Bundle.module.url(forResource: "content", withExtension: "json")
        else { throw ReviewError.notFound }
        guard let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(ReviewCatalog.self, from: data)
        else { throw ReviewError.invalidContent }
        guard catalog.version == 1 else { throw ReviewError.unsupported }
        guard catalog.release > 0, !catalog.problems.isEmpty,
              Set(catalog.problems.map { $0.id }).count == catalog.problems.count
        else { throw ReviewError.invalidContent }
        for problem in catalog.problems {
            let ids = Set(problem.parts.map { $0.id })
            guard problem.revision > 0, !problem.stem.isEmpty, ids.count == problem.parts.count,
                  !problem.solutions.isEmpty,
                  Set(problem.solutions.map { $0.id }).count == problem.solutions.count,
                  problem.solutions.allSatisfy({ !$0.proof.isEmpty && ids.isSuperset(of: $0.partIds) }),
                  ids.allSatisfy({ id in problem.solutions.contains { $0.partIds.isEmpty || $0.partIds.contains(id) } })
            else { throw ReviewError.invalidContent }
        }
        return catalog
    }
}
