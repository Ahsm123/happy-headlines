import http from 'k6/http';
import { sleep } from 'k6';
export const options = { vus: 1, iterations: 10 };
export default function () {
    const r = http.post('http://comment-api:8080/api/v1/comments',
        JSON.stringify({ articleId: '00000000-0000-0000-0000-000000000001', commentText: 'k6 demo' }),
        { headers: { 'Content-Type': 'application/json' } });
    const filtered = r.status === 201 ? JSON.parse(r.body).isFiltered : '-';
    console.log(`#${__ITER + 1}  ${r.status}  ${Math.round(r.timings.duration)} ms  isFiltered=${filtered}`);
    sleep(0.5);
}
