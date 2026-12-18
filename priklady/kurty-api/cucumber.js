// Konfigurácia cucumber-js. Výsledok behu ide do REPORT_DIR (predvolene reports/).
const reportDir = process.env.REPORT_DIR || 'reports';

module.exports = {
  default: {
    paths: ['features/**/*.feature'],
    require: ['features/support/**/*.js', 'features/step_definitions/**/*.js'],
    format: ['progress', `json:${reportDir}/cucumber-report.json`],
  },
};
