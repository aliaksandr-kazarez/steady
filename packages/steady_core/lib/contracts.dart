/// Shared behaviour suites built on `package:test`. A source runs
/// `glucoseSourceContract()`; a storage implementation runs the repository
/// suites, the same ones the in-memory fakes pass. Import from test files
/// only.
library;

export 'src/contracts/glucose_source_contract.dart';
export 'src/contracts/repository_contracts.dart';
