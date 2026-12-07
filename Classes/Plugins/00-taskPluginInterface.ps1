class TaskPluginInterface {
    <#
    .SYNOPSIS
    Interface class for task plugins

    .DESCRIPTION
    This class defines the interface that all task plugins must implement.
    It provides abstract methods for parameter validation and execution.
    Derived plugins must implement these methods to be compatible with the task management system.

    EXECUTION MODEL:
    - Each task receives a fresh plugin instance (per-task instantiation pattern).
    - This prevents cross-contamination between tasks and ensures a clean state for each execution.
    - Plugins needing shared resources (database connections, caches, etc.) can implement a singleton pattern internally.
      Note: Singleton patterns need to be implemented carefully - they should not rely on the plugin instance itself
      being a singleton, but rather manage shared resources internally.
    
    PARAMETER FLOW:
    1. Plugin instance is created via [taskPluginRegistry]::GetPlugin($name)
    2. Parameters are set via SetParameters($params) — this triggers ValidateParameters()
    3. Validation happens early (fail-fast): errors are caught during setup, not during execution
    4. Execute() is called with no arguments; it uses stored parameters in $this.parameters
    5. RunTask() orchestrates this: calls Execute(), handles errors, and records the outcome and timing
       on the blank [StepAttempt] it is given

    .NOTES
    This is technically an abstract class rather than a true interface, but we use it to
    define the contract that all task plugins must follow.
    #>


    # Instance state
    [object] $parameters = $null
    [ForgeApi] $Api = $null


    TaskPluginInterface() {
        <#
        .SYNOPSIS
        Constructor for the TaskPluginInterface class.

        .DESCRIPTION
        Initializes a new instance of the TaskPluginInterface class.
        Optionally derived classes can pass parameters to initialize upfront.
        #>
    }
    TaskPluginInterface([object]$initialParameters) {
        <#
        .SYNOPSIS
        Constructor for the TaskPluginInterface class with initial parameters.

        .DESCRIPTION
        Initializes a new instance of the TaskPluginInterface class and sets the initial parameters.
        This triggers parameter validation via SetParameters().

        .PARAMETER initialParameters
        The initial parameters object to set and validate.
        #>
        $this.SetParameters($initialParameters)
    }


    [void] SetApi([ForgeApi] $api) {
        <#
        .SYNOPSIS
        Injects the optional plugin-facing API facade.

        .DESCRIPTION
        Plugins may call $this.Api.* for optional capabilities (variables, configuration, etc.).
        This is never required; plugins that don't need it can ignore it entirely.

        .PARAMETER api
        The ForgeApi facade instance to attach to this plugin.

        .NOTES
        Intentionally a plain setter, not a constructor: the caller (e.g. taskPluginRegistry.GetPlugin())
        builds the ForgeApi. This keeps construction decisions (like which API categories a plugin is
        permitted, per the future permissioning stretch goal) with the code that already knows which
        plugin is being created, instead of baking them into this shared base class.
        #>
        $this.Api = $api
    }


    #
    # Public Methods for Parameter Management
    #
    [void] SetParameters([object]$params) {
        <#
        .SYNOPSIS
        Sets and validates execution parameters for the plugin.

        .DESCRIPTION
        This method validates the provided parameters using the abstract ValidateParameters method,
        then stores them for use during execution. Validation happens upfront (fail-fast model):
        errors are caught during parameter setup, not during task execution.

        .PARAMETER params
        The parameters object to set and validate. This is typically a JSON object parsed from YAML.

        .NOTES
        Derived plugins must implement ValidateParameters() to perform plugin-specific validation.
        This method is called automatically if parameters are passed to the constructor.
        #>

        # We allow null parameters, but must initialize an empty hashtable for later validation checks
        if ($null -eq $params) {
            $params = @{}
        }

        $this.ValidateParameters($params)
        $this.parameters = $params
    }


    #
    # Abstract/Virtual Methods (Derived classes must implement)
    #
    [void] ValidateParameters([object]$params) {
        <#
        .SYNOPSIS
        Validates execution parameters for the plugin.

        .DESCRIPTION
        This abstract method must be implemented by derived plugin classes to validate
        parameters specific to their execution model. Validation happens during SetParameters(),
        allowing errors to be caught early (fail-fast).

        Derived classes should:
        - Check for required parameters
        - Validate parameter types
        - Check parameter constraints
        - Throw descriptive exceptions if validation fails

        .PARAMETER params
        The parameters object to validate.

        .NOTES
        This method is called by SetParameters() before parameters are stored.
        #>
        throw [System.NotImplementedException]::new("ValidateParameters method must be implemented by derived plugin")
    }

    [object] Execute() {
        <#
        .SYNOPSIS
        Executes a task using the plugin.

        .DESCRIPTION
        This abstract method must be implemented by derived plugin classes to perform the work
        associated with a task. The method should use the stored $this.parameters instance variable
        to access execution parameters.

        .NOTES
        Derived plugins must implement this method to provide task execution functionality.
        Parameters should NOT be passed to this method; use $this.parameters instead.
        If parameters are not set before Execute() is called, this method should throw an appropriate error.
        #>
        throw [System.NotImplementedException]::new("Execute method must be implemented by derived plugin")
    }


    [void] RunTask([StepAttempt] $attempt) {
        <#
        .SYNOPSIS
        Executes the task once, recording the outcome on the given attempt.

        .DESCRIPTION
        This method orchestrates task execution by calling Execute() and recording the
        outcome (success, return value, error, timing) on the [StepAttempt] it is given.
        This is a concrete method that should be called instead of Execute() directly.

        Afterwards the attempt holds:
        - Success:       $true if Execute() completed, $false if it threw
        - Object:        The return value from Execute() (if successful)
        - Error:         The exception that was thrown (if failed)
        - StartTime:     DateTime when execution started
        - EndTime:       DateTime when execution ended
        - ExecutionTime: Execution duration in seconds

        .PARAMETER attempt
        A blank [StepAttempt] to fill in.  The caller ([StepItem]) adds it to the step's
        [StepItemResult] afterwards and decides the step's final status; RunTask only describes
        this one attempt.

        .NOTES
        Internal framework code should call this method, not Execute() directly.
        Parameters must be set via SetParameters() before calling this method; otherwise it
        throws without touching the attempt.
        #>

        # Pre-flight Checks
        if ($null -eq $attempt) {
            throw [System.ArgumentNullException]::new('attempt', 'RunTask() needs a [StepAttempt] to record the outcome on')
        }
        if ($null -eq $this.parameters) {
            throw [System.InvalidOperationException]::new("Parameters must be set via SetParameters() before calling Execute()")
        }

        # Execute
        $attempt.Start()
        try {
            $rtn = $this.Execute()
            $attempt.Succeed($rtn)
        }
        catch {
            $attempt.Fail($_)
        }
    }


    static [hashtable] PluginInfo() {
        <#
        .SYNOPSIS
        Returns metadata about the plugin, including its name and version.

        .DESCRIPTION
        This static method provides information about the plugin. It must be implemented
        by derived plugin classes to return a hashtable containing at least the Name and Version.

        .OUTPUTS
        A hashtable with the following required keys:
        - Name: Globally unique plugin name (string)
        - Version: Plugin version (string)

        The following are recommended keys:
        - Description: A brief description of the plugin (string)
        - Author: The author of the plugin (string)
        - License: The license under which the plugin is distributed, ideally as an SPDX identifier such as 'MIT' (string)
        - URL: Where to find the plugin, such as its repository or documentation page (string)

        Get-ForgeTaskPlugins displays Name, Version, Author, License and Description, and also returns URL.
        #>
        throw [System.NotImplementedException]::new("PluginInfo method must be implemented by derived plugin")
    }


    static [void] Reset() {
        <#
        .SYNOPSIS
        Optional hook to clear any static/shared state the plugin owns.

        .DESCRIPTION
        Called by Reset-ForgeState -Plugins for every registered task plugin. The default
        implementation does nothing. Plugins that keep shared resources (singletons, caches,
        credentials, etc.) can define their own static Reset() to clear them.

        A hook defined on a shared base class (e.g. AsanaTaskPluginBase) is invoked only once,
        no matter how many registered plugins inherit it.

        .NOTES
        Optional. Must be safe to call repeatedly and when no state has been created yet.
        #>
    }

}
