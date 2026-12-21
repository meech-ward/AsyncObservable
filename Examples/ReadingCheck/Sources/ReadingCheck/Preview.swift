import ReadingKit

// This consumer needs only the domain and Swift's built-in stream type.
func verifyBoundedPreview(_ preview: AsyncThrowingStream<Int, any Error>) async throws {
  var values: [Int] = []
  do {
    for try await value in preview { values.append(value) }
    preconditionFailure("Expected the third reading to exceed preview capacity")
  }
  catch Inspection.Problem.overrun {
    precondition(values == [3200, 3200])
    print("Preview:", values, "then overflow")
  }
}
