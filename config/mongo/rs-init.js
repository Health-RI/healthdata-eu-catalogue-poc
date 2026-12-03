// Initiates replica set rs0 (1 primary + 1 secondary), or reports that it already is. Run by rs-init.sh.
try {
  var st = rs.status();
  if (st.ok === 1) {
    print("already-initiated");
  } else {
    printjson(st);
  }
} catch (e) {
  if (e.code === 94 || /no replset config/i.test(e.message)) {
    var r = rs.initiate({
      _id: "rs0",
      members: [
        { _id: 0, host: "mongodb:27017", priority: 2 },
        { _id: 1, host: "mongodb-secondary:27018", priority: 1 }
      ]
    });
    print("initiate ok=" + r.ok + (r.errmsg ? (" err=" + r.errmsg) : ""));
  } else {
    print("error code=" + e.code + " msg=" + e.message);
  }
}
