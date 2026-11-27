import SwiftUI

/// Live view: redraws the cat continuously (30 fps while awake, slower asleep).
struct CatView: View {
    let model: CatModel

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            Canvas { ctx, size in
                CatRenderer.draw(ctx, size: size,
                                 model: model,
                                 now: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
    }
}

/// Static view for snapshots, rendered at a fixed moment.
struct CatStillView: View {
    let model: CatModel
    let now: Double

    var body: some View {
        Canvas { ctx, size in
            CatRenderer.draw(ctx, size: size, model: model, now: now)
        }
    }
}
