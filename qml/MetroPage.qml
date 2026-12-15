pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

/*!
  Root item of every OOBE screen: the Metro black background plus the
  navigation helpers.

  Navigation must go through these functions. `StackView.view` resolves
  against the object the expression is evaluated for, and NavBar signal
  handlers run in NavBar's own scope — one level below the page — where
  `StackView.view` is null. Functions declared here are members of the page
  (a direct StackView child), so `StackView.view` resolves correctly.
*/
Rectangle {
    id: page
    color: "#000000"

    //! The StackView hosting this page, or null when there is none.
    function stackView() {
        return StackView.view
    }

    function pushPage(name) {
        stackView().push(Qt.resolvedUrl(name))
    }

    function popPage() {
        stackView().pop()
    }
}
