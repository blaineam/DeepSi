#!/bin/bash

# run_tests.sh - Run Deepsi tests from command line
# Usage: ./run_tests.sh [unit|ui|all]

set -e

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"

# Default simulator (update the name based on available simulators on your machine)
DESTINATION="platform=iOS Simulator,name=iPhone 17,OS=latest"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

print_header() {
    echo ""
    echo "============================================"
    echo "$1"
    echo "============================================"
    echo ""
}

run_unit_tests() {
    print_header "Running Unit Tests (DeepsiTests)"

    xcodebuild test \
        -project Deepsi.xcodeproj \
        -scheme Deepsi \
        -destination "$DESTINATION" \
        -only-testing:DeepsiTests \
        -resultBundlePath TestResults/UnitTests.xcresult \
        CODE_SIGN_IDENTITY="" \
        CODE_SIGNING_REQUIRED=NO \
        2>&1 | xcpretty || {
            echo -e "${RED}Unit tests failed!${NC}"
            return 1
        }

    echo -e "${GREEN}Unit tests passed!${NC}"
}

run_ui_tests() {
    print_header "Running UI Tests (DeepsiUITests)"

    xcodebuild test \
        -project Deepsi.xcodeproj \
        -scheme Deepsi \
        -destination "$DESTINATION" \
        -only-testing:DeepsiUITests \
        -resultBundlePath TestResults/UITests.xcresult \
        CODE_SIGN_IDENTITY="" \
        CODE_SIGNING_REQUIRED=NO \
        2>&1 | xcpretty || {
            echo -e "${RED}UI tests failed!${NC}"
            return 1
        }

    echo -e "${GREEN}UI tests passed!${NC}"
}

run_all_tests() {
    print_header "Running All Tests"

    xcodebuild test \
        -project Deepsi.xcodeproj \
        -scheme Deepsi \
        -destination "$DESTINATION" \
        -resultBundlePath TestResults/AllTests.xcresult \
        CODE_SIGN_IDENTITY="" \
        CODE_SIGNING_REQUIRED=NO \
        2>&1 | xcpretty || {
            echo -e "${RED}Tests failed!${NC}"
            return 1
        }

    echo -e "${GREEN}All tests passed!${NC}"
}

# Check if xcpretty is installed
if ! command -v xcpretty &> /dev/null; then
    echo -e "${YELLOW}Note: xcpretty not found. Install with 'gem install xcpretty' for prettier output.${NC}"
    echo "Running with raw xcodebuild output..."
    # Redefine functions without xcpretty
    run_unit_tests() {
        print_header "Running Unit Tests (DeepsiTests)"
        xcodebuild test \
            -project Deepsi.xcodeproj \
            -scheme Deepsi \
            -destination "$DESTINATION" \
            -only-testing:DeepsiTests \
            CODE_SIGN_IDENTITY="" \
            CODE_SIGNING_REQUIRED=NO
    }
    run_ui_tests() {
        print_header "Running UI Tests (DeepsiUITests)"
        xcodebuild test \
            -project Deepsi.xcodeproj \
            -scheme Deepsi \
            -destination "$DESTINATION" \
            -only-testing:DeepsiUITests \
            CODE_SIGN_IDENTITY="" \
            CODE_SIGNING_REQUIRED=NO
    }
    run_all_tests() {
        print_header "Running All Tests"
        xcodebuild test \
            -project Deepsi.xcodeproj \
            -scheme Deepsi \
            -destination "$DESTINATION" \
            CODE_SIGN_IDENTITY="" \
            CODE_SIGNING_REQUIRED=NO
    }
fi

# Create test results directory
mkdir -p TestResults

# Main script
case "${1:-all}" in
    unit)
        run_unit_tests
        ;;
    ui)
        run_ui_tests
        ;;
    all)
        run_all_tests
        ;;
    *)
        echo "Usage: $0 [unit|ui|all]"
        echo ""
        echo "Options:"
        echo "  unit  - Run only unit tests (DeepsiTests)"
        echo "  ui    - Run only UI tests (DeepsiUITests)"
        echo "  all   - Run all tests (default)"
        exit 1
        ;;
esac

echo ""
echo -e "${GREEN}Done!${NC}"
