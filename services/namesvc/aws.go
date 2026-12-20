package main

import (
	"context"
	"errors"
	"fmt"
	"log"
	"strconv"
	"strings"
	"time"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb"
	ddb "github.com/aws/aws-sdk-go-v2/service/dynamodb/types"
	"github.com/aws/aws-sdk-go-v2/service/route53"
	r53 "github.com/aws/aws-sdk-go-v2/service/route53/types"
)

const (
	recordTTL   = 60
	syncTimeout = 45 * time.Second
	labelPrefix = "label#"
)

type dynamoStore struct {
	db    *dynamodb.Client
	table string
}

func str(s string) ddb.AttributeValue { return &ddb.AttributeValueMemberS{Value: s} }
func num(n int64) ddb.AttributeValue {
	return &ddb.AttributeValueMemberN{Value: strconv.FormatInt(n, 10)}
}
func key(pk string) map[string]ddb.AttributeValue {
	return map[string]ddb.AttributeValue{"pk": str(pk)}
}

func conditionFailed(err error) bool {
	var cf *ddb.ConditionalCheckFailedException
	return errors.As(err, &cf)
}

func (d *dynamoStore) create(ctx context.Context, label string, in install) (bool, error) {
	_, err := d.db.PutItem(ctx, &dynamodb.PutItemInput{
		TableName: &d.table,
		Item: map[string]ddb.AttributeValue{
			"pk":         str(labelPrefix + label),
			"secretHash": str(in.SecretHash),
			"created":    num(in.Created.Unix()),
			"lastSeen":   num(in.LastSeen.Unix()),
		},
		ConditionExpression: aws.String("attribute_not_exists(pk)"),
	})
	if conditionFailed(err) {
		return false, nil
	}
	return err == nil, err
}

func (d *dynamoStore) get(ctx context.Context, label string) (install, error) {
	out, err := d.db.GetItem(ctx, &dynamodb.GetItemInput{TableName: &d.table, Key: key(labelPrefix + label), ConsistentRead: aws.Bool(true)})
	if err != nil {
		return install{}, err
	}
	if out.Item == nil {
		return install{}, errNotFound
	}
	return toInstall(out.Item), nil
}

func (d *dynamoStore) touch(ctx context.Context, label, ip string, now time.Time) error {
	expr := "SET lastSeen = :n"
	vals := map[string]ddb.AttributeValue{":n": num(now.Unix())}
	if ip != "" {
		expr += ", ip = :ip"
		vals[":ip"] = str(ip)
	}
	_, err := d.db.UpdateItem(ctx, &dynamodb.UpdateItemInput{
		TableName: &d.table, Key: key(labelPrefix + label),
		UpdateExpression: &expr, ExpressionAttributeValues: vals,
		ConditionExpression: aws.String("attribute_exists(pk)"),
	})
	if conditionFailed(err) {
		return errNotFound
	}
	return err
}

func (d *dynamoStore) count(ctx context.Context, src string, limit int, now time.Time) (bool, error) {
	_, err := d.db.UpdateItem(ctx, &dynamodb.UpdateItemInput{
		TableName:                 &d.table,
		Key:                       key("rl#" + src + "#" + now.UTC().Format(time.DateOnly)),
		UpdateExpression:          aws.String("ADD #c :one SET #t = :ttl"),
		ConditionExpression:       aws.String("attribute_not_exists(#c) OR #c < :limit"),
		ExpressionAttributeNames:  map[string]string{"#c": "count", "#t": "ttl"},
		ExpressionAttributeValues: map[string]ddb.AttributeValue{":one": num(1), ":limit": num(int64(limit)), ":ttl": num(now.Add(48 * time.Hour).Unix())},
	})
	if conditionFailed(err) {
		return false, nil
	}
	return err == nil, err
}

func (d *dynamoStore) all(ctx context.Context) (map[string]install, error) {
	found := map[string]install{}
	p := dynamodb.NewScanPaginator(d.db, &dynamodb.ScanInput{
		TableName:                 &d.table,
		FilterExpression:          aws.String("begins_with(pk, :p)"),
		ExpressionAttributeValues: map[string]ddb.AttributeValue{":p": str(labelPrefix)},
	})
	for p.HasMorePages() {
		page, err := p.NextPage(ctx)
		if err != nil {
			return nil, err
		}
		for _, item := range page.Items {
			pk := item["pk"].(*ddb.AttributeValueMemberS).Value
			found[pk[len(labelPrefix):]] = toInstall(item)
		}
	}
	return found, nil
}

func (d *dynamoStore) remove(ctx context.Context, label string) error {
	_, err := d.db.DeleteItem(ctx, &dynamodb.DeleteItemInput{TableName: &d.table, Key: key(labelPrefix + label)})
	return err
}

func toInstall(item map[string]ddb.AttributeValue) install {
	s := func(k string) string {
		if v, ok := item[k].(*ddb.AttributeValueMemberS); ok {
			return v.Value
		}
		return ""
	}
	t := func(k string) time.Time {
		if v, ok := item[k].(*ddb.AttributeValueMemberN); ok {
			n, _ := strconv.ParseInt(v.Value, 10, 64)
			return time.Unix(n, 0)
		}
		return time.Time{}
	}
	return install{SecretHash: s("secretHash"), IP: s("ip"), Created: t("created"), LastSeen: t("lastSeen")}
}

type route53DNS struct {
	r53    *route53.Client
	zoneID string
}

// change waits for INSYNC after an upsert, as Let's Encrypt validates as soon as we reply.
func (d *route53DNS) change(ctx context.Context, del bool, name, typ, value string) error {
	action := r53.ChangeActionUpsert
	if del {
		action = r53.ChangeActionDelete
	}
	out, err := d.r53.ChangeResourceRecordSets(ctx, &route53.ChangeResourceRecordSetsInput{
		HostedZoneId: &d.zoneID,
		ChangeBatch: &r53.ChangeBatch{Changes: []r53.Change{{
			Action: action,
			ResourceRecordSet: &r53.ResourceRecordSet{
				Name: &name, Type: r53.RRType(typ), TTL: aws.Int64(recordTTL),
				ResourceRecords: []r53.ResourceRecord{{Value: &value}},
			},
		}}},
	})
	var bad *r53.InvalidChangeBatch
	if del && errors.As(err, &bad) {
		return errNotFound
	}
	if err != nil {
		return fmt.Errorf("route53 %s %s %s: %w", action, typ, name, err)
	}
	if del {
		return nil
	}
	start := time.Now()
	if err := route53.NewResourceRecordSetsChangedWaiter(d.r53, func(o *route53.ResourceRecordSetsChangedWaiterOptions) {
		o.MinDelay, o.MaxDelay = 2*time.Second, 5*time.Second
	}).Wait(ctx, &route53.GetChangeInput{Id: out.ChangeInfo.Id}, syncTimeout); err != nil {
		return fmt.Errorf("route53 wait %s: %w", name, err)
	}
	log.Printf("route53 %s %s %s %s (in sync after %s)", action, typ, name, value, time.Since(start).Round(time.Second))
	return nil
}

func (d *route53DNS) list(ctx context.Context) ([]record, error) {
	var recs []record
	p := route53.NewListResourceRecordSetsPaginator(d.r53, &route53.ListResourceRecordSetsInput{HostedZoneId: &d.zoneID})
	for p.HasMorePages() {
		page, err := p.NextPage(ctx)
		if err != nil {
			return nil, err
		}
		for _, rs := range page.ResourceRecordSets {
			if rs.AliasTarget != nil {
				continue
			}
			for _, rr := range rs.ResourceRecords {
				recs = append(recs, record{name: strings.TrimSuffix(aws.ToString(rs.Name), "."), typ: string(rs.Type), value: aws.ToString(rr.Value)})
			}
		}
	}
	return recs, nil
}
