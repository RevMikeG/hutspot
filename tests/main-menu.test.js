const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')

const root = path.join(__dirname, '..')
const pages = fs.readdirSync(path.join(root, 'qml/pages')).filter(n => n.endsWith('.qml'))
pages.push('../components/WebAuth.qml')
for (const name of pages) {
    const source = fs.readFileSync(path.join(root, 'qml/pages', name), 'utf8')
    assert.match(source, /PullDownMenu\s*\{[\s\S]*?text:\s*qsTr\("Main menu"\)[\s\S]*?onClicked:\s*app\.openMainMenu\(\)/, name)
}
const app = fs.readFileSync(path.join(root, 'qml/hutspot.qml'), 'utf8')
assert.match(app, /function openMainMenu\(\)/)
assert.match(app, /components\/NavigationMenuDialog\.qml/)
const history = fs.readFileSync(path.join(root, 'qml/pages/History.qml'), 'utf8')
assert.ok(history.indexOf('PullDownMenu {') < history.indexOf('header: Column'), 'history pulley belongs to list')
console.log('PASS: main menu available in all pages and authorization')
