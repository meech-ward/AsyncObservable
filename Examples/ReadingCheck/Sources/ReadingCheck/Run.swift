import AsyncObservable
import ReadingKit

@main
enum Run {
  static func main() async throws {
    let inspection = Inspection()
    let feed = inspection.progress
    let recorder = await inspection.readings()
    let preview = await inspection.readings(capacity: 2)

    // Register before submitting. Wait to read until both batches have finished.
    _ = try await inspection.submit(["bad", "3200"])
    _ = try await inspection.submit(["3200", "5200", "3100"])
    let result = await inspection.finish()

    var displayed: [Counts] = []
    for await counts in feed.latestValues {
      displayed.append(counts)
      print("Latest batch totals: \(counts.accepted) accepted, \(counts.rejected) rejected")
    }
    precondition(displayed == [result], "Expected one final batch from latestValues")
    precondition(result == feed.current && result.accepted == 3 && result.rejected == 2)

    var saved: [Int] = []
    for try await value in recorder { saved.append(value) }
    precondition(saved == [3200, 3200, 3100])
    print("Recording:", saved)
    try await verifyBoundedPreview(preview)
  }
}
