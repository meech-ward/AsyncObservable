#if canImport(SwiftUI)
  import AsyncObservable
  import ReadingKit
  import SwiftUI

  struct Report: View {
    let job: Inspection

    var body: some View {
      let batch = job.progress.tracked
      Text("\(batch.processed) readings, \(batch.rejected) rejected")
    }
  }
#endif
