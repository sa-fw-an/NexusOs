pragma Singleton
import Quickshell
import "fuzzysort.js" as FuzzySort

/**
 * Wrapper for FuzzySort that works with Quickshell's imports
 */

Singleton {
    function go(...args) {
        return FuzzySort.go(...args)
    }

    function prepare(...args) {
        return FuzzySort.prepare(...args)
    }
}

