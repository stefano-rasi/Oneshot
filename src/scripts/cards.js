// Compact view: toggled with the Compact button or the V key,
// and remembered in the browser.
const cards = document.querySelector('.cards-view')
const button = document.getElementById('compact-button')

function setCompact(compact) {
    cards.classList.toggle('compact', compact)
    button.classList.toggle('selected', compact)

    localStorage.setItem('compact', compact)
}

function toggleCompact() {
    setCompact(!cards.classList.contains('compact'))
}

setCompact(localStorage.getItem('compact') == 'true')

button.addEventListener('click', toggleCompact)

document.addEventListener('keydown', (event) => {
    if (event.ctrlKey || event.shiftKey || event.altKey || event.metaKey) return

    if (event.key == 'v') toggleCompact()
})
