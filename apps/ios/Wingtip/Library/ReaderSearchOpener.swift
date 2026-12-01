import SwiftUI
import UIKit

/// Opens the reader's search from the keyboard (⌘F) as its button's tap
/// opens it. Where the bar has room the search is a field and `isPresented`
/// puts it up; where it has not (an iPad mini's or an 11-inch iPad's
/// width, with Back, Forward, Markup, Bookmark, Contents and More beside
/// it) the system folds it into a Search button, which neither
/// `isPresented` nor `searchFocused` unfolds (iPadOS 27.2: both tried on
/// the iPad mini, the field never came, where a tap on the button brought
/// it; DocumentsIPadTests, 2026-12-01). SwiftUI's search is the navigation
/// item's UISearchController, made active here as the button makes it.
@MainActor
final class ReaderSearchOpener {
    fileprivate weak var view: UIView?

    /// The search of the bar the probe sits under, made active and its
    /// field given the keyboard. Nothing where there is none.
    func open() {
        var responder: UIResponder? = view
        while let next = responder?.next {
            if let controller = next as? UIViewController, let search = Self.search(of: controller) {
                search.isActive = true
                search.searchBar.becomeFirstResponder()
                return
            }
            responder = next
        }
    }

    /// The search controller on a controller's own item, or on the item
    /// its navigation controller shows.
    private static func search(of controller: UIViewController) -> UISearchController? {
        controller.navigationItem.searchController
            ?? controller.navigationController?.topViewController?.navigationItem.searchController
    }
}

/// The probe the reader puts behind its page (`searchOpener(_:)`): an empty
/// UIKit view from which the opener finds its bar.
private struct ReaderSearchProbe: UIViewRepresentable {
    let opener: ReaderSearchOpener

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        opener.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}

extension View {
    /// Tells `opener` where this view is, to find the search of its bar.
    func searchOpener(_ opener: ReaderSearchOpener) -> some View {
        background(ReaderSearchProbe(opener: opener))
    }
}
