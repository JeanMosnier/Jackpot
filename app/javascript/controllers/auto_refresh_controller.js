import { Controller } from "@hotwired/stimulus"

// Se connecte à data-controller="auto-refresh"
export default class extends Controller {
  // Déclare les "values" que le contrôleur attend du HTML
  // Le type (String, Number, etc.) est important
  static values = {
    url: String,
    interval: { type: Number, default: 15000 } // Valeur par défaut de 15s
  }

  connect() {
    console.log(`Auto-refresh connecté. URL: ${this.urlValue}, Interval: ${this.intervalValue}ms`)

    // Si l'URL n'est pas fournie dans le HTML, on ne fait rien.
    if (!this.hasUrlValue) {
      console.error("L'attribut data-auto-refresh-url-value est manquant.", this.element)
      return
    }

    // Lance le rafraîchissement à intervalle régulier
    this.timer = setInterval(() => {
      this.refresh()
    }, this.intervalValue)
  }

  disconnect() {
    // Stoppe le timer quand l'élément disparaît de la page
    if (this.timer) {
      clearInterval(this.timer)
    }
  }

  async refresh() {
    console.log("Rafraîchissement en cours...")
    try {
      const response = await fetch(this.urlValue) // Utilise this.urlValue

      if (!response.ok) {
        throw new Error(`Erreur réseau: ${response.statusText}`)
      }

      const html = await response.text()
      this.element.innerHTML = html

    } catch (e) {
      console.error("Le rafraîchissement automatique a échoué :", e)
    }
  }
}
