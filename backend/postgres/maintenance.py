"""Explicit operator maintenance; default is read-only storage summary.

Use a dedicated restricted tarvoka_online_maintenance role and standard
libpq environment configuration. No credentials in arguments or output.
Never starts a scheduler or deletes receipts/results.
"""
import argparse
import json

ROLE='tarvoka_online_maintenance'
TABLES=frozenset(('matches','accepted_orders','invitations','public_tickets','lobby_identifiers','match_results','ranked_tickets','ranked_entries','ranked_ledger','match_turn_clocks','ranked_players','ranked_seasons','ranked_templates','player_profiles','workshop_submissions','workshop_ratings','workshop_reports','workshop_rating_totals'))


def validate_summary(value):
    if type(value) is not dict or set(value)!={'ok','tables','expired_pending_capped','expired_count_cap'} or value['ok'] is not True or value['expired_count_cap']!=1025:
        raise RuntimeError('invalid storage summary')
    rows=value['tables']; counts=value['expired_pending_capped']
    if type(rows) is not list or len(rows)!=len(TABLES) or type(counts) is not dict or set(counts)!={'invitations','public_rooms','ranked'} or any(type(n) is not int or not 0<=n<=1025 for n in counts.values()):
        raise RuntimeError('invalid storage summary fields')
    names=set()
    for row in rows:
        if type(row) is not dict or set(row)!={'table','total_bytes','estimated_rows'} or row['table'] not in TABLES or row['table'] in names or any(type(row[k]) is not int or row[k]<0 for k in ('total_bytes','estimated_rows')):
            raise RuntimeError('invalid storage table summary')
        names.add(row['table'])
    return value

def run(connect, *, apply=False, batch=128, max_batches=1):
    if type(apply) is not bool or type(batch) is not int or not 1<=batch<=256 or type(max_batches) is not int or not 1<=max_batches<=16:
        raise ValueError('maintenance bounds')
    report={'batches':[]}
    with connect() as conn:
        role=conn.execute("SELECT current_user,rolsuper,rolbypassrls, EXISTS(SELECT 1 FROM pg_auth_members WHERE member=r.oid) FROM pg_roles r WHERE rolname=current_user").fetchone()
        if role!=(ROLE,False,False,False):
            raise RuntimeError('restricted maintenance role required')
        report['before']=validate_summary(conn.execute("SELECT tarvoka_online.storage_summary()").fetchone()[0])
        if apply:
            # Each bounded sweep is independently committed. No loop based on
            # untrusted result values can exceed the explicit batch limit.
            for _ in range(max_batches):
                row=conn.execute("SELECT tarvoka_online.expire_lobby_batch(%s)",(batch,)).fetchone()[0]
                if not isinstance(row,dict) or set(row)!={'ok','invitations','public_rooms','ranked','payload_bytes_removed','batch_limit_per_table'} or row.get('ok') is not True or row['batch_limit_per_table']!=batch:
                    raise RuntimeError('invalid sweep receipt')
                if any(type(row[k]) is not int or not 0<=row[k]<=batch for k in ('invitations','public_rooms','ranked')) or type(row['payload_bytes_removed']) is not int or not 0<=row['payload_bytes_removed']<=2*batch*1048576:
                    raise RuntimeError('invalid sweep counters')
                conn.commit()
                report['batches'].append(row)
                if max(row['invitations'],row['public_rooms'],row['ranked'])<batch:
                    break
            report['after']=validate_summary(conn.execute("SELECT tarvoka_online.storage_summary()").fetchone()[0])
    return report

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apply-expiry',action='store_true',help='Explicitly expire old pending requests; retain replay IDs.')
    parser.add_argument('--batch',type=int,default=128)
    parser.add_argument('--max-batches',type=int,default=1)
    args=parser.parse_args()
    try:
        import psycopg
        result=run(lambda:psycopg.connect(connect_timeout=5,options='-c statement_timeout=15000 -c lock_timeout=2000'),
                   apply=args.apply_expiry,batch=args.batch,max_batches=args.max_batches)
    except Exception:
        # Do not print DSN, private rows or exception diagnostics with credentials.
        # A previous bounded batch may have committed; rerun summary safely.
        parser.exit(1,'Maintenance failed. Check restricted role and database locally; consult summary before retrying.\n')
    print(json.dumps(result,sort_keys=True))

if __name__=='__main__':
    main()
