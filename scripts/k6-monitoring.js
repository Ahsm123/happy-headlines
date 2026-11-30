// Blandet trafik på tværs af tre services i 30 s, så der er logs, traces og metrics at kigge på.
import http from 'k6/http';

const json = { headers: { 'Content-Type': 'application/json' } };
const scenario = (exec, rate) => ({
    executor: 'constant-arrival-rate', exec, rate, timeUnit: '1s', duration: '30s',
    preAllocatedVUs: 10, maxVUs: 50,
});

export const options = {
    scenarios: {
        publish: scenario('publish', 2),
        latest: scenario('latest', 10),
        comment: scenario('comment', 2),
    },
};

export function publish() {
    http.post('http://publisher-api:8080/api/v1/publications',
        JSON.stringify({ title: 'k6 monitoring', content: 'x'.repeat(500), author: 'k6', region: 'Europe' }), json);
}

export function latest() {
    http.get('http://article-lb/api/v1/latest/articles?count=10');
}

export function comment() {
    http.post('http://comment-api:8080/api/v1/comments',
        JSON.stringify({ articleId: '00000000-0000-0000-0000-000000000001', commentText: 'k6 monitoring' }), json);
}
