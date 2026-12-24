import SwiftUI

struct ContentView: View {
    @State private var reloadToken = 0
    @State private var isLoading = true

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("Student Resident Portal")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Button {
                    reloadToken += 1
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Reload student portal")
            }
            .padding(.leading, 18)
            .padding(.trailing, 8)
            .frame(height: 54)
            .background(Color(red: 20/255, green: 31/255, blue: 88/255))

            ZStack {
                StudentPortalWebView(reloadToken: reloadToken, isLoading: $isLoading)
                    .background(Color.white)

                if isLoading {
                    ProgressView("Loading Student Portal…")
                        .padding(18)
                        .background(.regularMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .background(Color.white)
        .preferredColorScheme(.light)
    }
}
