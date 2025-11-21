import 'dart:async';
import 'package:floor/floor.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

part 'app_database.g.dart';

@entity
class ShoppingItem {
  @primaryKey
  final int? id;
  final String name;
  final int quantity;

  ShoppingItem({this.id, required this.name, required this.quantity});
}

@dao
abstract class ShoppingItemDao {
  @Query('SELECT * FROM ShoppingItem')
  Future<List<ShoppingItem>> findAllItems();

  @insert
  Future<int> insertItem(ShoppingItem item);

  @delete
  Future<void> deleteItem(ShoppingItem item);
}

@Database(version: 1, entities: [ShoppingItem])
abstract class AppDatabase extends FloorDatabase {
  ShoppingItemDao get shoppingItemDao;
}
