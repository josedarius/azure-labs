// Values for main.bicep. The pipeline sets these environment variables per job,
// so the same file serves every environment.
//
// Author: Darius James · https://cloudwithdarius.de

using './main.bicep'

param prefix = readEnvironmentVariable('INFRA_PREFIX', 'lab12')
param environment = readEnvironmentVariable('INFRA_ENVIRONMENT', 'dev')
param tags = {
  Owner: readEnvironmentVariable('INFRA_OWNER', 'unassigned')
  DeployedBy: 'github-actions'
}
