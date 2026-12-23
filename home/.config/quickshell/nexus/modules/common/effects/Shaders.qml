pragma Singleton
import Quickshell

Singleton {
    function url(name: string): string { return `file://${Quickshell.shellPath("modules/common/effects/shaders/")}${name}.qsb`; }
}
