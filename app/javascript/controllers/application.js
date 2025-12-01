// app/javascript/controllers/application.js
import { Application } from "@hotwired/stimulus"

const application = Application.start()

// Activer le mode debug uniquement en environnement de développement.
// process.env.NODE_ENV est disponible si tu utilises webpack/esbuild/vite.
if (typeof process !== "undefined" && process.env && process.env.NODE_ENV === "development") {
  application.debug = true
  // Utile pour debug dans la console (ex: Stimulus.inspect)
  window.Stimulus = application
}

export { application }
