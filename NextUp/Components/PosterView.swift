import SwiftUI
import Kingfisher
import NextUpKit

struct PosterView: View {
    let path: String?
    var size: TMDBImage.PosterSize = .large

    var body: some View {
        KFImage(TMDBImage.posterURL(path: path, size: size))
            .resizable()
            .fade(duration: 0.2)
            .placeholder {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.quaternary)
                    .overlay {
                        Image(systemName: "tv")
                            .foregroundStyle(.secondary)
                    }
            }
            .aspectRatio(2 / 3, contentMode: .fill)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
