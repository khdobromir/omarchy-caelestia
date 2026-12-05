#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
libraries="${1:?Pass the installation prefix}/lib/qt6/qml/Caelestia/lib"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

qt_flags=$(pkg-config --cflags --libs Qt6Qml)
read -r -a qt_args <<< "$qt_flags"
"${CXX:-c++}" -std=c++20 -I "$repo/plugin/src/Caelestia" -x c++ - -x none \
    -L "$libraries" -lcaelestia-services -lcaelestia-core "${qt_args[@]}" -o "$tmp/check" <<'CPP'
#include <cstdio>
#include <cstdlib>

#include <QCoreApplication>
#include <QJsonArray>

#include "Services/hyprdevices.hpp"
#include "toaster.hpp"

using namespace Qt::StringLiterals;

int main(int argc, char** argv) {
    QCoreApplication app(argc, argv);
    caelestia::services::hypr::HyprDevices devices;
    auto toasts = caelestia::Toaster::instance()->toasts();
    const auto expectToasts = [&](qsizetype expected, const char* scenario) {
        qsizetype actual = 0;
        for (qsizetype i = 0; i < toasts.count(&toasts); ++i) {
            if (toasts.at(&toasts, i)->icon() == u"keyboard"_s)
                ++actual;
        }
        if (actual != expected) {
            std::fprintf(stderr, "%s: expected %lld layout toasts, got %lld\n",
                scenario, static_cast<long long>(expected), static_cast<long long>(actual));
            std::exit(EXIT_FAILURE);
        }
    };

    QJsonObject physical{{u"address"_s, u"1"_s}, {u"name"_s, u"at-translated-set-2-keyboard"_s},
        {u"main"_s, false}, {u"active_keymap"_s, u"Russian"_s}};
    QJsonObject fcitx{{u"address"_s, u"2"_s}, {u"name"_s, u"hl-virtual-keyboard-fcitx5"_s},
        {u"main"_s, true}, {u"active_keymap"_s, u"Russian"_s}};
    QJsonObject external{{u"address"_s, u"3"_s}, {u"name"_s, u"external-keyboard"_s},
        {u"main"_s, false}, {u"active_keymap"_s, u"English (US)"_s}};
    const auto refresh = [&] {
        devices.updateLastIpcObject({{u"keyboards"_s, QJsonArray{physical, fcitx, external}}});
    };

    refresh();
    expectToasts(0, "Startup");

    fcitx[u"active_keymap"_s] = u"English (US)"_s;
    refresh();
    expectToasts(0, "Fcitx focus refresh");

    physical[u"active_keymap"_s] = u"English (US)"_s;
    refresh();
    expectToasts(1, "Physical layout changed while Fcitx is main");

    physical[u"active_keymap"_s] = u"Russian"_s;
    external[u"active_keymap"_s] = u"Russian"_s;
    refresh();
    expectToasts(2, "Two keyboards changed in one device update");

    fcitx[u"main"_s] = false;
    physical[u"main"_s] = true;
    refresh();
    expectToasts(2, "Changed main device without changing layout");

    physical[u"active_keymap"_s] = u"English (US)"_s;
    refresh();
    expectToasts(3, "Changed layout of the main physical keyboard");
}
CPP

XDG_CONFIG_HOME="$tmp/config" LD_LIBRARY_PATH="$libraries" "$tmp/check"
