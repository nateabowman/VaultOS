#!/bin/bash
# VaultOS Package Build Script
# Builds all custom RPM packages

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PACKAGES_DIR="$PROJECT_ROOT/packages"
BUILD_DIR="$PROJECT_ROOT/build/packages"
RPMBUILD_DIR="$HOME/rpmbuild"

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${GREEN}=== VaultOS Package Build Script ===${NC}"

# Setup RPM build environment
if [ ! -d "$RPMBUILD_DIR" ]; then
    echo "Setting up RPM build directories..."
    mkdir -p "$RPMBUILD_DIR"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}
fi

# Function to build a package
build_package() {
    local spec_file="$1"
    local package_name=$(basename "$spec_file" .spec)
    
    echo -e "${GREEN}Building package: $package_name${NC}"
    
    # Extract version from spec file (check %define version first, then Version: line)
    local version=$(grep -E "^%define version|^%define_version" "$spec_file" | awk '{print $3}' | head -1 | tr -d '\n\r ')
    if [ -z "$version" ]; then
        version=$(grep -E "^Version:" "$spec_file" | awk '{print $2}' | head -1 | sed 's/%{version}//' | tr -d '\n\r ')
    fi
    if [ -z "$version" ] || [[ "$version" == *"%"* ]]; then
        version="1.0.0"
        echo -e "${YELLOW}Warning: Could not find version in spec, using default: $version${NC}"
    fi
    
    # Copy spec file to SPECS
    cp "$spec_file" "$RPMBUILD_DIR/SPECS/"
    
    # Prepare sources - create tarball with correct version in name
    if [ -d "$PACKAGES_DIR/$package_name" ]; then
        local tarball_name="${package_name}-${version}.tar.gz"
        # Create a temporary directory with the versioned name
        local temp_dir=$(mktemp -d)
        cp -r "$PACKAGES_DIR/$package_name" "$temp_dir/${package_name}-${version}"
        tar -czf "$RPMBUILD_DIR/SOURCES/$tarball_name" \
            -C "$temp_dir" "${package_name}-${version}" || {
            rm -rf "$temp_dir"
            echo -e "${RED}Failed to create tarball for $package_name${NC}"
            return 1
        }
        rm -rf "$temp_dir"
        echo "Created source tarball: $tarball_name"
    else
        echo -e "${YELLOW}Warning: Package directory not found: $PACKAGES_DIR/$package_name${NC}"
    fi
    
    # Build the package (without debuginfo to avoid empty debugsourcefiles issues)
    rpmbuild -ba --nodebuginfo "$RPMBUILD_DIR/SPECS/$package_name.spec" || {
        echo -e "${RED}Failed to build $package_name${NC}"
        return 1
    }
    
    echo -e "${GREEN}Successfully built $package_name${NC}"
}

# Build all packages (continue on errors to build as many as possible)
BUILT_COUNT=0
FAILED_COUNT=0
if [ -d "$PACKAGES_DIR" ]; then
    for spec_file in "$PACKAGES_DIR"/*/*.spec; do
        if [ -f "$spec_file" ]; then
            if build_package "$spec_file"; then
                BUILT_COUNT=$((BUILT_COUNT + 1))
            else
                FAILED_COUNT=$((FAILED_COUNT + 1))
                echo -e "${YELLOW}Continuing with other packages...${NC}"
            fi
        fi
    done
else
    echo -e "${YELLOW}No packages directory found. Skipping package build.${NC}"
fi

echo -e "${GREEN}Package build complete!${NC}"
echo "Built $BUILT_COUNT packages successfully, $FAILED_COUNT failed"
echo "Built packages are in: $RPMBUILD_DIR/RPMS/"

# Exit successfully if at least one package built
if [ $BUILT_COUNT -gt 0 ]; then
    exit 0
else
    exit 1
fi
