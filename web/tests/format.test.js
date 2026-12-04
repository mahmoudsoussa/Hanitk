import test from 'node:test';
import assert from 'node:assert/strict';
import { escapeHtml, dzd, isImage, photoPath, orderStatus } from '../src/lib/format.js';

test('escapes untrusted order and message content', () => {
 assert.equal(escapeHtml('<img src=x onerror="oops">'), '&lt;img src=x onerror=&quot;oops&quot;&gt;');
});
test('formats currency in dinars and handles zero', () => {
 assert.match(dzd(1200), /دج/);
 assert.match(dzd(0), /0/);
});
test('accepts only small images', () => {
 assert.equal(isImage({type:'image/png',size:1024}),true);
 assert.equal(isImage({type:'text/html',size:1024}),false);
 assert.equal(isImage({type:'image/jpeg',size:1048577}),false);
});
test('image path is scoped under the order id', () => {
 let path=photoPath('order-test',{type:'image/webp'});
 assert.match(path,/^order-test\/[a-f0-9-]+\.webp$/);
});
test('completed delivery has a label', () => {
 assert.equal(orderStatus.delivered,'تم التسليم');
});
