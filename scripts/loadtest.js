import http from 'k6/http';
import { Trend } from 'k6/metrics';
const threads = new Trend('threads');
export const options = { vus: 50, duration: '30s' };
export default function () {
    const r = http.get(`http://article-api-1:8080/demo/${__ENV.MODE}`);
    threads.add(Number(r.headers['X-Threads']));
}
