// Minimal stand-in for https://github.com/<repo>/releases, for installer tests.
//
//   node fake-releases.mjs <dir>
//
// <dir>/latest           version that /releases/latest redirects to
// <dir>/v1.2.3/<asset>   served at /releases/download/v1.2.3/<asset>
// <dir>/port, <dir>/log  written by this server
import fs from 'node:fs'
import http from 'node:http'
import path from 'node:path'

const dir = process.argv[2]
http.createServer((req, res) => {
    const url = req.url.replace(/^\/releases\//, '')
    fs.appendFileSync(path.join(dir, 'log'), `${req.method} ${url}\n`)
    if (url === 'latest') {
        const file = path.join(dir, 'latest')
        const to = fs.existsSync(file) ? `/releases/tag/v${fs.readFileSync(file, 'utf8').trim()}` : '/releases/none'
        res.writeHead(302, { Location: `http://${req.headers.host}${to}` }).end()
        return
    }
    if (url.startsWith('tag/') || url === 'none') {
        res.writeHead(200).end()
        return
    }
    const asset = /^download\/(v[\d.]+)\/([\w.-]+)$/.exec(url)
    const file = asset && path.join(dir, asset[1], asset[2])
    if (!file || !fs.existsSync(file)) {
        res.writeHead(404).end()
        return
    }
    res.writeHead(200, { 'Content-Length': fs.statSync(file).size })
    if (req.method === 'HEAD') res.end()
    else fs.createReadStream(file).pipe(res)
}).listen(0, '127.0.0.1', function () {
    fs.writeFileSync(path.join(dir, 'port'), String(this.address().port))
})
