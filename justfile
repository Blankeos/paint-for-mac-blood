# Uses the Blood that package.blood pins. `blood` finds it by itself.
export PATH := env('PATH') + ":" + home_directory() + "/.blood/bin"

default:
    just --list

[doc('Run the app from source')]
run:
    blood run

[doc('Build build/paint')]
build:
    mkdir -p build
    blood build --release -o build/paint

test:
    blood test

[doc('Types only')]
check:
    blood check

[doc('Build "dist/Paint for Mac Blood.app"')]
bundle:
    scripts/bundle.sh

[doc('Time the app off screen: strokes, zoom, fill, undo, export')]
measure:
    scripts/measure.sh
