// Values for main.bicep. Nothing environment-specific is written here:
// deploy.ps1 (or your pipeline) sets the environment variables, and the
// second argument is only a fallback for a quick local build.
//
// Author: Darius James · https://cloudwithdarius.de

using './main.bicep'

param prefix = readEnvironmentVariable('LAB_PREFIX', 'lab09')
param environment = readEnvironmentVariable('LAB_ENVIRONMENT', 'dev')
param containers = [
  'uploads'
  'reports'
]
param tags = {
  Owner: readEnvironmentVariable('LAB_OWNER', 'unassigned')
  Project: 'azure-labs'
}
