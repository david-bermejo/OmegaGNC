# Simulink simulation adapter contract (v1)

The verification engine consumes a test definition (one normalized table row)
plus a scenario configuration. It no longer constructs scenario-specific
Simulink overrides directly. Deterministic execution, serial Monte Carlo and the
isolated benchmark worker share `prepare_simulation_input` and
`evaluate_simulation_output`. The actual `sim` call remains in the caller so
that a returned SimulationOutput is retained if an evaluator fails.

## Backward compatibility

Omitting `ADAPTER` selects `configure_scenario_simulink`. That compatibility
adapter implements the old convention exactly: inject `scenario` into the
selected model workspace and set StopTime from `cfg.simulation.stop_time`.
No edits to existing models, scenarios, evaluators or StrictDoc documents are
required. Previously normalized test tables without an `adapter` column also
use the default. New imports always expose an `adapter` column.

## Adapting a different project

An adapter is a named MATLAB function on the project search path. It receives
the test row and configuration and returns one `Simulink.SimulationInput` for
`test.model`. Specify a model name without a file extension. The adapter may
set model parameters, model/base-workspace variables via SimulationInput,
block parameters, external inputs or initial states using the standard
Simulink API. It must not simulate the model, edit/save source models, mutate
persistent workspaces, or change global execution state. The framework cannot
sandbox MATLAB code; specifications and adapters must be trusted project code.
Use tracked project files for the adapter and its dependencies so that the
existing Git provenance can hash them; external or ignored dependencies are
not covered by the source snapshot.

Example for a model whose input is a Constant block called Command:

```matlab
function in = configure_my_model(test,cfg)
    in = Simulink.SimulationInput(test.model);
    in = setBlockParameter(in,test.model+"/Command", ...
        'Value',num2str(cfg.amplitude,17));
    in = setModelParameter(in,StopTime=string(cfg.duration));
end
```

A scenario can now return `struct('amplitude',3,'duration',0.2)` instead of
following the OmegaGNC timing/spacecraft layout. Evaluators keep their existing
contract `[metrics,units] = evaluator(simOut,cfg)`. Monte Carlo continues to
require a scalar struct containing its dispersion definitions. Each sampled
configuration is passed independently to the same adapter.

To opt in, declare `ADAPTER: configure_my_model` in the relevant TEST_CASE.
Your StrictDoc TEST_CASE grammar must first allow the optional string field:

```text
- TITLE: ADAPTER
  TYPE: String
  REQUIRED: False
```

Place this entry in the existing FIELDS list of TEST_CASE (match its indentation
and update all equivalent grammar definitions if there are multiple). The
original .sdoc/.sgra files were not present in the supplied archive, so this
patch does not alter them. Existing OmegaGNC tests need no grammar change.

## Execution and traceability

`prepare_simulation_input(test,cfg[,options])` checks the adapter name, its
resolution, the returned type and model identity. Optional SimulationMode and
FastRestart overrides are used by the benchmark; omitted options preserve
existing simulation settings. `evaluate_simulation_output` rejects captured
simulation errors before calling the evaluator. Thrown simulation errors are
still classified as ERROR by the campaign runner. No changes to sampling,
aggregation, RNG policy or evidence storage format are required.

The normalized test definition (including adapter name) is archived in the
campaign and each test MAT file and shown in the Excel/HTML test specification.
Adapter entry points are included as an explicit static dependency seed, with
the same advisory scope as model/scenario/evaluator dependencies. Changing the
ADAPTER field is a semantic test change; it invalidates acceptance-only
reevaluation. Old evidence remains readable but is not automatically reusable.

The performance pilot still enforces the original GNC-specific restrictions,
including the default adapter. Worker initialization, stochastic equivalence
and generic parallel execution are separate future tasks. No new toolbox or
Python dependency has been added.

## Tests

```matlab
results = runtests("engineering/tests/test_simulation_adapter.m");
assertSuccess(results);
```

The new MATLAB tests cover legacy behavior, import compatibility, invalid
adapters, model identity, execution options, captured errors, and deterministic
and Monte Carlo execution of a synthetic Constant -> To Workspace model using
block-parameter overrides rather than a scenario workspace variable. The model
is created in memory and closed without saving. Fixture functions live in the
test directory. Run the entire project suite afterward.
