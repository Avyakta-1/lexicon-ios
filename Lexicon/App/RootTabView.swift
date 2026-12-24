import SwiftUI

public enum AppTab: Hashable, Sendable {
    case home
    case search
    case favourites
    case learn
    case settings
}

struct RootTabView: View {
    let database: DictionaryDatabase
    @State private var selectedTab: AppTab = .home
    @State private var shouldFocusSearch = false

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                HomeView(
                    database: database,
                    onJumpToSearch: {
                        shouldFocusSearch = true
                        selectedTab = .search
                    },
                    onJumpToLearn: {
                        selectedTab = .learn
                    }
                )
            }

            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search) {
                SearchView(
                    database: database,
                    shouldFocusSearch: $shouldFocusSearch
                )
            }

            Tab("Favourites", systemImage: "bookmark", value: AppTab.favourites) {
                FavouritesView(database: database)
            }

            Tab("Learn", systemImage: "graduationcap", value: AppTab.learn) {
                LearnHomeView(database: database)
            }

            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                SettingsView(database: database)
            }
        }
    }
}
